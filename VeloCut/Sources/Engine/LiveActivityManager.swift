import ActivityKit
import Foundation
import UIKit

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var currentActivity: Any?
    private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid

    private init() {}

    func beginBackgroundWork() {
        endBackgroundWork()
        backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "VeloCutBackgroundRender") { [weak self] in
            self?.endBackgroundWork()
        }
    }

    func endBackgroundWork() {
        if backgroundTaskID != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskID)
            backgroundTaskID = .invalid
        }
    }

    func start(projectTitle: String, resolutionBadge: String, stageTitle: String, detailText: String) {
        beginBackgroundWork()

        guard #available(iOS 16.2, *) else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        // End stale activity if any
        if let existing = currentActivity as? Activity<ExportActivityAttributes> {
            Task {
                await existing.end(nil, dismissalPolicy: .immediate)
            }
            currentActivity = nil
        }

        let attributes = ExportActivityAttributes(
            projectTitle: projectTitle,
            resolutionBadge: resolutionBadge
        )
        let state = ExportActivityAttributes.ContentState(
            progress: 0.02,
            stageTitle: stageTitle,
            detailText: detailText,
            isFinished: false,
            isFailed: false
        )

        do {
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(600))
            let activity = try Activity<ExportActivityAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            currentActivity = activity
        } catch {
            // Silently fall back to in-app floating pill if certificate lacks Live Activity entitlement
            currentActivity = nil
        }
    }

    func update(progress: Double, stageTitle: String, detailText: String) {
        guard #available(iOS 16.2, *) else { return }
        guard let activity = currentActivity as? Activity<ExportActivityAttributes> else { return }

        let state = ExportActivityAttributes.ContentState(
            progress: min(max(progress, 0.0), 1.0),
            stageTitle: stageTitle,
            detailText: detailText,
            isFinished: false,
            isFailed: false
        )
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(300))
        Task {
            await activity.update(content)
        }
    }

    func finish(success: Bool, stageTitle: String, detailText: String) {
        defer { endBackgroundWork() }

        guard #available(iOS 16.2, *) else { return }
        guard let activity = currentActivity as? Activity<ExportActivityAttributes> else { return }

        let finalState = ExportActivityAttributes.ContentState(
            progress: success ? 1.0 : 0.0,
            stageTitle: stageTitle,
            detailText: detailText,
            isFinished: success,
            isFailed: !success
        )
        let content = ActivityContent(state: finalState, staleDate: Date().addingTimeInterval(30))
        Task {
            await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(8)))
        }
        currentActivity = nil
    }
}
