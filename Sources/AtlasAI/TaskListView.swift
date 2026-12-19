import SwiftUI
import Foundation

struct RexTask: Identifiable, Codable {
    let id: UUID
    var text: String
    var done: Bool

    init(text: String, done: Bool = false) {
        self.id = UUID()
        self.text = text
        self.done = done
    }
}

@MainActor
final class TaskStore: ObservableObject {
    @Published var tasks: [RexTask] = [] {
        didSet { persist() }
    }
    private let key = "rex.tasks"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([RexTask].self, from: data) {
            tasks = decoded
        }
    }

    func add(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        tasks.insert(RexTask(text: trimmed.prefix(1).uppercased() + trimmed.dropFirst()), at: 0)
    }

    func toggle(_ task: RexTask) {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        tasks[i].done.toggle()
    }

    func remove(_ task: RexTask) {
        tasks.removeAll { $0.id == task.id }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(tasks) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

struct TaskListWindowView: View {
    @ObservedObject var store: TaskStore
    let onClose: () -> Void
    @State private var newTask = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("TASKS")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(1.5)
                    .foregroundColor(Theme.textSecondary)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Theme.textSecondary)
                        .frame(width: 22, height: 22)
                        .background(Theme.panelRaised)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(16)

            Divider().overlay(Theme.stroke)

            ScrollView {
                VStack(spacing: 6) {
                    ForEach(store.tasks) { task in
                        HStack(spacing: 10) {
                            Button {
                                withAnimation(Theme.spring) { store.toggle(task) }
                            } label: {
                                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(task.done ? Theme.rex : Theme.textSecondary)
                            }
                            .buttonStyle(.plain)

                            Text(task.text)
                                .font(.system(size: 12.5))
                                .foregroundColor(task.done ? Theme.textSecondary : Theme.textPrimary)
                                .strikethrough(task.done)
                            Spacer()
                            Button {
                                withAnimation(Theme.spring) { store.remove(task) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10))
                                    .foregroundColor(Theme.textSecondary)
                            }
                            .buttonStyle(.plain)
                            .opacity(0.6)
                        }
                        .padding(10)
                        .background(Theme.panelRaised)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    if store.tasks.isEmpty {
                        Text("No tasks yet. Try saying \"Jarvis, add a task to…\"")
                            .font(.system(size: 11.5))
                            .foregroundColor(Theme.textSecondary)
                            .padding(.top, 24)
                    }
                }
                .padding(14)
            }

            Divider().overlay(Theme.stroke)

            HStack(spacing: 8) {
                TextField("New task…", text: $newTask)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.textPrimary)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 10)
                    .background(Theme.panelRaised)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .onSubmit {
                        store.add(newTask)
                        newTask = ""
                    }
            }
            .padding(12)
        }
        .frame(width: 320, height: 440)
        .background(Theme.panel)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.4), radius: 24)
    }
}
