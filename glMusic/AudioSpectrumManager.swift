//
//  AudioSpectrumManager.swift
//  glMusic
//
//  Created by go love on 11/13/26.
//

import Foundation
import AVFoundation
import MediaToolbox
import Accelerate
import os

/// 实时音频三频段（低音、中音、高音）频谱分析引擎
/// 基于 MTAudioProcessingTap 挂载到 AVPlayerItem 音频管线，零延迟截取 PCM 数据，
/// 并通过 Apple Accelerate (vDSP FFT) 毫秒级提取 Bass / Mid / Treble 能量与物理弹簧打击回弹。
final class AudioSpectrumManager: @unchecked Sendable {
    static let shared = AudioSpectrumManager()

    /// 经过物理平滑后的三频归一化高度 (0.0 ~ 1.0)
    /// - bass: 低音（底鼓、808贝斯、重低音，20Hz ~ 250Hz）
    /// - mid: 中音（人声歌唱、钢琴、主旋律吉他，250Hz ~ 3500Hz）
    /// - treble: 高音（踩镲、镲片、空气感高频，3500Hz ~ 16000Hz）
    var currentLevels: (bass: CGFloat, mid: CGFloat, treble: CGFloat) = (0, 0, 0)

    /// 当前是否有真实音频信号输入（若音轨未就绪或缓冲静音，则为 false，平滑回退至基准动效）
    var isAudioActive: Bool = false

    // MARK: - Ring Buffer (线程安全无锁环形采样池)

    private let sampleCapacity = 2048
    var sampleBuffer = [Float](repeating: 0, count: 2048)
    var sampleBufferLock = os_unfair_lock()
    var hasNewSamples: Bool = false

    // MARK: - FFT & Accelerate Setup

    let log2n = 10 // 1024 points (~21.3ms @ 48kHz)
    let fftSize = 1024
    let fftSetup: FFTSetup
    var hannWindow: [Float]

    // MARK: - Reusable FFT Buffers (杜绝 30 FPS 渲染循环中的频繁堆内存分配)

    var localSamplesBuffer: [Float]
    var windowedBuffer: [Float]
    var realpBuffer: [Float]
    var imagpBuffer: [Float]
    var magsBuffer: [Float]

    // MARK: - AGC & Beat Detection (自动增益与动态瞬态重拍检测)

    var peakBass: Float = 0.20
    var peakMid: Float = 0.20
    var peakTreble: Float = 0.20

    var avgBass: Float = 0.0
    var avgMid: Float = 0.0
    var avgTreble: Float = 0.0
    var isBandTrackerInitialized: Bool = false

    // MARK: - Physics State (Attack / Decay 弹簧回弹物理模型)

    var smoothedBass: Float = 0
    var smoothedMid: Float = 0
    var smoothedTreble: Float = 0

    // MARK: - Tap & Format State

    struct TapFormat {
        var sampleRate: Double = 44100.0
        var channels: UInt32 = 2
        var isFloat: Bool = true
        var isNonInterleaved: Bool = true
        var bitsPerChannel: UInt32 = 32
    }

    private var tapFormats: [UUID: TapFormat] = [:]
    var currentTapFormat = TapFormat()
    private let itemTapIDs = NSMapTable<AVPlayerItem, NSUUID>.weakToStrongObjects()

    /// Each player item owns its own tap. During crossfade the incoming tap becomes the
    /// active source so callbacks from the outgoing player cannot overwrite its samples.
    private final class TapContext {
        weak var manager: AudioSpectrumManager?
        let id: UUID

        init(manager: AudioSpectrumManager, id: UUID) {
            self.manager = manager
            self.id = id
        }
    }

    var activeTapID: UUID?

    private init() {
        self.fftSetup = vDSP_create_fftsetup(vDSP_Length(log2n), FFTRadix(kFFTRadix2))!
        var window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        self.hannWindow = window

        self.localSamplesBuffer = [Float](repeating: 0, count: fftSize)
        self.windowedBuffer = [Float](repeating: 0, count: fftSize)
        self.realpBuffer = [Float](repeating: 0, count: fftSize / 2)
        self.imagpBuffer = [Float](repeating: 0, count: fftSize / 2)
        self.magsBuffer = [Float](repeating: 0, count: fftSize / 2)
    }

    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    // MARK: - Tap Format Lifecycle

    private func handlePrepare(format: AudioStreamBasicDescription, maxFrames: CMItemCount, tapID: UUID) {
        let isFloat = (format.mFormatFlags & AudioFormatFlags(kAudioFormatFlagIsFloat)) != 0
        let isNonInterleaved = (format.mFormatFlags & AudioFormatFlags(kAudioFormatFlagIsNonInterleaved)) != 0
        let sampleRate = format.mSampleRate > 0 ? format.mSampleRate : 44100.0
        let parsed = TapFormat(
            sampleRate: sampleRate,
            channels: max(1, format.mChannelsPerFrame),
            isFloat: isFloat,
            isNonInterleaved: isNonInterleaved,
            bitsPerChannel: format.mBitsPerChannel
        )

        os_unfair_lock_lock(&sampleBufferLock)
        tapFormats[tapID] = parsed
        if activeTapID == tapID {
            currentTapFormat = parsed
        }
        os_unfair_lock_unlock(&sampleBufferLock)
    }

    private func handleUnprepare(tapID: UUID) {
        os_unfair_lock_lock(&sampleBufferLock)
        tapFormats.removeValue(forKey: tapID)
        os_unfair_lock_unlock(&sampleBufferLock)
    }

    // MARK: - MTAudioProcessingTap Setup

    private func makeAudioTap(id: UUID) -> MTAudioProcessingTap? {
        let context = TapContext(manager: self, id: id)
        let clientPtr = UnsafeMutableRawPointer(Unmanaged.passRetained(context).toOpaque())
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: clientPtr,
            init: { tap, clientInfo, tapStorageOut in
                tapStorageOut.pointee = clientInfo
            },
            finalize: { tap in
                let storage = MTAudioProcessingTapGetStorage(tap)
                Unmanaged<TapContext>.fromOpaque(storage).release()
            },
            prepare: { tap, maxFrames, processingFormat in
                let storage = MTAudioProcessingTapGetStorage(tap)
                let context = Unmanaged<TapContext>.fromOpaque(storage).takeUnretainedValue()
                context.manager?.handlePrepare(
                    format: processingFormat.pointee,
                    maxFrames: maxFrames,
                    tapID: context.id
                )
            },
            unprepare: { tap in
                let storage = MTAudioProcessingTapGetStorage(tap)
                let context = Unmanaged<TapContext>.fromOpaque(storage).takeUnretainedValue()
                context.manager?.handleUnprepare(tapID: context.id)
            },
            process: { tap, numberFrames, flags, bufferListInOut, numberFramesOut, flagsOut in
                let status = MTAudioProcessingTapGetSourceAudio(
                    tap,
                    numberFrames,
                    bufferListInOut,
                    flagsOut,
                    nil,
                    numberFramesOut
                )
                guard status == noErr else { return }

                let storage = MTAudioProcessingTapGetStorage(tap)
                let context = Unmanaged<TapContext>.fromOpaque(storage).takeUnretainedValue()
                context.manager?.ingestPCM(
                    bufferListPointer: bufferListInOut,
                    numberFrames: numberFrames,
                    tapID: context.id
                )
            }
        )

        var tap: MTAudioProcessingTap?
        let status = MTAudioProcessingTapCreate(
            kCFAllocatorDefault,
            &callbacks,
            kMTAudioProcessingTapCreationFlag_PreEffects,
            &tap
        )
        guard status == noErr else {
            Unmanaged<TapContext>.fromOpaque(clientPtr).release()
            print("⚠️ [AudioSpectrum] 创建 MTAudioProcessingTap 失败: \(status)")
            return nil
        }
        return tap
    }

    private func registerTap(_ tapID: UUID, for item: AVPlayerItem, activateImmediately: Bool) {
        os_unfair_lock_lock(&sampleBufferLock)
        itemTapIDs.setObject(tapID as NSUUID, forKey: item)
        if activateImmediately {
            activeTapID = tapID
            if let fmt = tapFormats[tapID] {
                currentTapFormat = fmt
            }
        }
        os_unfair_lock_unlock(&sampleBufferLock)
    }

    private func updateActiveTapID(_ tapID: UUID) {
        os_unfair_lock_lock(&sampleBufferLock)
        activeTapID = tapID
        if let fmt = tapFormats[tapID] {
            currentTapFormat = fmt
        }
        os_unfair_lock_unlock(&sampleBufferLock)
    }

    /// 将音频探针挂载到指定的 AVPlayerItem 上
    @MainActor
    func attachTap(to item: AVPlayerItem, activateImmediately: Bool = true) async {
        do {
            let tracks = try await item.asset.loadTracks(withMediaType: .audio)
            guard let track = tracks.first else { return }

            let tapID = UUID()
            guard let tap = makeAudioTap(id: tapID) else { return }
            registerTap(tapID, for: item, activateImmediately: activateImmediately)

            let params = AVMutableAudioMixInputParameters(track: track)
            params.audioTapProcessor = tap
            let mix = AVMutableAudioMix()
            mix.inputParameters = [params]
            item.audioMix = mix
            #if DEBUG
            print("🎧 [AudioSpectrum] 成功挂载音频实时频谱监听探针")
            #endif
        } catch {
            #if DEBUG
            print("⚠️ [AudioSpectrum] 挂载音频探针异常: \(error)")
            #endif
        }
    }

    /// 切换当前生效的频谱数据源到指定 AVPlayerItem 对应的探针
    @MainActor
    func activateTap(for item: AVPlayerItem?) {
        guard let item else { return }
        os_unfair_lock_lock(&sampleBufferLock)
        let tapID = itemTapIDs.object(forKey: item) as UUID?
        os_unfair_lock_unlock(&sampleBufferLock)
        if let tapID {
            updateActiveTapID(tapID)
        }
    }

    // MARK: - Real-time Audio Ingestion (音频实时线程)

    private func ingestPCM(
        bufferListPointer: UnsafeMutablePointer<AudioBufferList>,
        numberFrames: CMItemCount,
        tapID: UUID
    ) {
        guard numberFrames > 0 else { return }

        os_unfair_lock_lock(&sampleBufferLock)
        defer { os_unfair_lock_unlock(&sampleBufferLock) }

        guard activeTapID == tapID else { return }

        let fmt = currentTapFormat
        let buffers = UnsafeMutableAudioBufferListPointer(bufferListPointer)
        guard !buffers.isEmpty, let firstData = buffers[0].mData else { return }

        let bytesPerSample = max(1, Int(fmt.bitsPerChannel) / 8)
        let channelsPerBuffer = fmt.isNonInterleaved ? 1 : max(1, Int(fmt.channels))
        let maxFramesInFirstBuffer = Int(buffers[0].mDataByteSize) / (bytesPerSample * channelsPerBuffer)
        var count = min(Int(numberFrames), sampleCapacity, maxFramesInFirstBuffer)

        let secondData: UnsafeMutableRawPointer?
        if fmt.isNonInterleaved && buffers.count > 1, let ch1Data = buffers[1].mData {
            let maxFramesInSecondBuffer = Int(buffers[1].mDataByteSize) / bytesPerSample
            count = min(count, maxFramesInSecondBuffer)
            secondData = ch1Data
        } else {
            secondData = nil
        }

        guard count > 0 else { return }

        // 保证 sampleBuffer[0..<fftSize] 始终是连续的最新窗口：
        // 若回调帧数少于 fftSize，先左移保留旧尾部采样，再将新采样追加到窗口末尾
        let writeCount = min(count, fftSize)
        let sourceOffset = count - writeCount
        let destinationOffset: Int
        if writeCount < fftSize {
            let keepCount = fftSize - writeCount
            sampleBuffer.withUnsafeMutableBufferPointer { dest in
                let ptr = dest.baseAddress!
                memmove(ptr, ptr.advanced(by: writeCount), keepCount * MemoryLayout<Float>.stride)
            }
            destinationOffset = keepCount
        } else {
            destinationOffset = 0
        }

        let didWrite = sampleBuffer.withUnsafeMutableBufferPointer { dest -> Bool in
            let dPtr = dest.baseAddress!.advanced(by: destinationOffset)

            if fmt.isFloat && fmt.bitsPerChannel == 32 {
                Self.writeNormalizedSamples(
                    as: Float.self,
                    firstData: firstData,
                    secondData: secondData,
                    sourceOffset: sourceOffset,
                    channelsPerBuffer: channelsPerBuffer,
                    isNonInterleaved: fmt.isNonInterleaved,
                    channels: Int(fmt.channels),
                    count: writeCount,
                    to: dPtr
                ) { $0.isFinite ? $0 : 0 }
                return true
            } else if !fmt.isFloat && fmt.bitsPerChannel == 16 {
                Self.writeNormalizedSamples(
                    as: Int16.self,
                    firstData: firstData,
                    secondData: secondData,
                    sourceOffset: sourceOffset,
                    channelsPerBuffer: channelsPerBuffer,
                    isNonInterleaved: fmt.isNonInterleaved,
                    channels: Int(fmt.channels),
                    count: writeCount,
                    to: dPtr
                ) { Float($0) / 32768.0 }
                return true
            } else if !fmt.isFloat && fmt.bitsPerChannel == 32 {
                let scale: Float = 1.0 / 2147483648.0
                Self.writeNormalizedSamples(
                    as: Int32.self,
                    firstData: firstData,
                    secondData: secondData,
                    sourceOffset: sourceOffset,
                    channelsPerBuffer: channelsPerBuffer,
                    isNonInterleaved: fmt.isNonInterleaved,
                    channels: Int(fmt.channels),
                    count: writeCount,
                    to: dPtr
                ) { Float($0) * scale }
                return true
            }
            return false
        }
        if didWrite {
            hasNewSamples = true
        }
    }

    private static func writeNormalizedSamples<Sample>(
        as type: Sample.Type,
        firstData: UnsafeMutableRawPointer,
        secondData: UnsafeMutableRawPointer?,
        sourceOffset: Int,
        channelsPerBuffer: Int,
        isNonInterleaved: Bool,
        channels: Int,
        count: Int,
        to destination: UnsafeMutablePointer<Float>,
        normalize: (Sample) -> Float
    ) {
        let channel0 = firstData.assumingMemoryBound(to: type).advanced(by: sourceOffset * channelsPerBuffer)
        if let secondData {
            let channel1 = secondData.assumingMemoryBound(to: type).advanced(by: sourceOffset)
            for idx in 0..<count {
                destination[idx] = (normalize(channel0[idx]) + normalize(channel1[idx])) * 0.5
            }
        } else if !isNonInterleaved && channels >= 2 {
            for idx in 0..<count {
                destination[idx] = (normalize(channel0[idx * channels]) + normalize(channel0[idx * channels + 1])) * 0.5
            }
        } else {
            for idx in 0..<count {
                destination[idx] = normalize(channel0[idx])
            }
        }
    }

    // MARK: - Analysis (按需驱动 30 FPS 频域解析与物理阻尼)

    /// 由动画渲染循环按需调用，执行单帧 FFT 频域能量提取与物理阻尼计算
    func updateLevelsForNextFrame() {
        performSpectrumAnalysis()
    }

}
