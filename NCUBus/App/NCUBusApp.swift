//
//  NCUBusApp.swift
//  NCUBus
//
//  Created by 李宗仁 on 2026/9/11.
//

import SwiftUI

@main
struct NCUBusApp: App {
    var body: some Scene {
        WindowGroup {
            RootTabView()
        }
    }
}

/// App 的最上層畫面：用分頁把「公車」跟「台鐵」兩個功能分開，
/// 之後要再加高鐵，只要在這裡多加一個 Tab 就好，
/// ContentView 跟 TrainScheduleView 本身完全不用改。
private struct RootTabView: View {
    var body: some View {
        TabView {
            RecommendationView()
                .tabItem {
                    Label("推薦", systemImage: "star")
                }

            ContentView()
                .tabItem {
                    Label("公車", systemImage: "bus")
                }

            TrainScheduleView()
                .tabItem {
                    Label("台鐵", systemImage: "tram")
                }

            THSRScheduleView()
                .tabItem {
                    Label("高鐵", systemImage: "tram.fill")
                }

            MetroView()
                .tabItem {
                    Label("捷運", systemImage: "tram.circle")
                }

            SettingsView()
                .tabItem {
                    Label("設定", systemImage: "gearshape")
                }
        }
    }
}
