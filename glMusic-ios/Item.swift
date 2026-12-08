//
//  Item.swift
//  glMusic-ios
//
//  Created by go love on 12/8/26.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
