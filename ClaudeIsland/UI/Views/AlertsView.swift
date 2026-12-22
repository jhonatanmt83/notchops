//
//  AlertsView.swift
//  NotchOps
//
//  Notices in their own tab
//

import SwiftUI

struct AlertsView: View {
    @ObservedObject var center: NoticeCenter

    var body: some View {
        if center.notices.isEmpty {
            Text("No alerts")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.4))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(center.notices) { notice in
                        NoticeRow(notice: notice) { center.dismiss(notice) }
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}
