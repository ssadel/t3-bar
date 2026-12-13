import SwiftUI

struct ThreadRowView: View {
    let thread: ThreadItem
    let isUnread: Bool
    let now: Date
    let action: () -> Void

    @State private var isHovered = false

    private var isEmphasized: Bool {
        thread.status != .done || isUnread
    }

    private var rowFill: Color {
        if thread.status == .needsInput {
            return Tone.amber.fill.opacity(isHovered ? 0.15 : 0.08)
        }
        return Color.primary.opacity(isHovered ? 0.06 : 0)
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                ThreadStatusIndicator(status: thread.status, isUnread: isUnread, now: now)
                    .frame(width: 16, height: 16)
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(thread.title)
                            .font(.system(size: 13, weight: isEmphasized ? .medium : .regular))
                            .foregroundStyle(isEmphasized ? .primary : .secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        Spacer(minLength: 4)

                        trailingTime
                    }
                    metadata
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(height: PopoverMetrics.rowHeight)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(rowFill)
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(thread.title)
    }

    private var metadata: some View {
        HStack(spacing: 6) {
            Text(thread.displayProject)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.primary.opacity(0.07))
                )

            if let model = thread.shortModelLabel {
                Text(model)
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            if let hint = statusHint {
                Text("·")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text(hint.text)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(hint.tone.ink)
                    .lineLimit(1)
                    .layoutPriority(1)
            }
        }
    }

    private var statusHint: (text: String, tone: Tone)? {
        if let attention = thread.attentionHint {
            return (attention, .amber)
        }
        if thread.status == .failed {
            return ("Failed", .red)
        }
        return nil
    }

    @ViewBuilder
    private var trailingTime: some View {
        if thread.status == .working {
            Text(thread.elapsedText(referenceDate: now))
                .font(.system(size: 11.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Tone.sky.ink)
        } else {
            Text(thread.relativeTimeText(referenceDate: now))
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
        }
    }
}

struct ThreadStatusIndicator: View {
    let status: ThreadStatus
    let isUnread: Bool
    let now: Date

    var body: some View {
        switch status {
        case .needsInput:
            ZStack {
                Circle()
                    .fill(Tone.amber.fill.opacity(0.25))
                    .frame(width: 14, height: 14)
                Circle()
                    .fill(Tone.amber.fill)
                    .frame(width: 7, height: 7)
            }
        case .working:
            WorkingRing(now: now)
        case .done where isUnread:
            Circle()
                .fill(Tone.emerald.fill)
                .frame(width: 7, height: 7)
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.tertiary)
        case .failed:
            ZStack {
                Circle()
                    .fill(Tone.red.fill.opacity(0.2))
                    .frame(width: 14, height: 14)
                Image(systemName: "exclamationmark")
                    .font(.system(size: 8, weight: .heavy))
                    .foregroundStyle(Tone.red.ink)
            }
        }
    }
}

private struct WorkingRing: View {
    let now: Date

    private var angle: Double {
        Double(Int(now.timeIntervalSince1970) % 1_000_000) * 90
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Tone.sky.fill.opacity(0.25), lineWidth: 1.75)
            Circle()
                .trim(from: 0, to: 0.3)
                .stroke(Tone.sky.fill, style: StrokeStyle(lineWidth: 1.75, lineCap: .round))
                .rotationEffect(.degrees(angle))
                .animation(.linear(duration: 1), value: angle)
        }
        .frame(width: 11, height: 11)
    }
}
