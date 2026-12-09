import ActivityKit
import Foundation

@available(iOS 16.2, *)
public struct ExportActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var progress: Double
        public var stageTitle: String
        public var detailText: String
        public var isFinished: Bool
        public var isFailed: Bool

        public init(
            progress: Double,
            stageTitle: String,
            detailText: String,
            isFinished: Bool = false,
            isFailed: Bool = false
        ) {
            self.progress = progress
            self.stageTitle = stageTitle
            self.detailText = detailText
            self.isFinished = isFinished
            self.isFailed = isFailed
        }
    }

    public var projectTitle: String
    public var resolutionBadge: String

    public init(projectTitle: String, resolutionBadge: String) {
        self.projectTitle = projectTitle
        self.resolutionBadge = resolutionBadge
    }
}
