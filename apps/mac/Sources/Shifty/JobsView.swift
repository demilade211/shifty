import ShiftyCore
import SwiftUI

/// Recent tasks and routine runs, with what came of each, to read later or do again.
struct JobsView: View {
    @ObservedObject var session: AssistantSession

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if session.jobs.jobs.isEmpty {
                ContentUnavailableView("Nothing yet", systemImage: "tray",
                                       description: Text("Tasks you give Shifty, and routines it runs on its own, show up here until Shifty quits."))
            } else {
                List(session.jobs.jobs) { job in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Image(systemName: job.outcome == .done ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .foregroundStyle(job.outcome == .done ? Theme.success : Theme.error)
                            if job.isRoutine { Text("Routine").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent) }
                            Text(job.question).font(.body.weight(.medium)).lineLimit(2)
                            Spacer()
                            Text(job.finishedAt, style: .time).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(job.result).font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                        HStack {
                            if job.steps > 0 { Text("\(job.steps) steps").font(.caption).foregroundStyle(.secondary) }
                            Spacer()
                            Button("Do it again") { session.ask(job.question) }.controlSize(.small)
                        }
                    }
                    .padding(.vertical, 4)
                }
                HStack {
                    Spacer()
                    Button("Clear") { session.clearJobs() }.padding(10)
                }
            }
        }
        .frame(minWidth: 460, minHeight: 360)
    }
}
