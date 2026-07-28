//
//  Item.swift
//  Grocery Master Phoenix
//
//  Created by Jorge Albarracin on 28/7/2026.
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
