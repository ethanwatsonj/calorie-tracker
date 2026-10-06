//
//  CalorieTrackerWidgetBundle.swift
//  CalorieTrackerWidget
//
//  Created by Ethan Watson on 4/23/26.
//

import WidgetKit
import SwiftUI
import CoreText

@main
struct CalorieTrackerWidgetBundle: WidgetBundle {
    init() {
        if let fontURL = Bundle.main.url(forResource: "HostGrotesk-VariableFont_wght", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil)
        }
    }

    var body: some Widget {
        CalorieTrackerWidget()
    }
}
