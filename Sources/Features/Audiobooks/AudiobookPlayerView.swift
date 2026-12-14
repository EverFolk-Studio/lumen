import LumenCore
import SwiftUI
import MediaPlayer

/// Full-screen audiobook player with OLED Cinema dark UI.
struct AudiobookPlayerView: View {
    @Environment(AudiobookPlayerManager.self) private var playerManager
    @Environment(\.dismiss) private var dismiss

    @State private var showChapters = false
    @State private var showBookmarks = false
    @State private var showSleepTimer = false
    @State private var showSpeedMenu = false
    @State private var newBookmarkTitle = ""
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        ZStack {
            LumenTheme.Colors.background.ignoresSafeArea()

            VStack(spacing: 0) {
                // Drag indicator + close button
                topBar

                // Cover artwork
                coverSection
                    .padding(.top, LumenTheme.Spacing.lg)
                    .padding(.bottom, LumenTheme.Spacing.xl)

                // Title, author, chapter
                infoSection
                    .padding(.horizontal, LumenTheme.Spacing.xl)
                    .padding(.bottom, LumenTheme.Spacing.xl)

                // Progress sliders (chapter + book)
                progressSection
                    .padding(.horizontal, LumenTheme.Spacing.xl)
                    .padding(.bottom, LumenTheme.Spacing.lg)

                // Transport controls
                transportControls
                    .padding(.horizontal, LumenTheme.Spacing.xl)
                    .padding(.bottom, LumenTheme.Spacing.xl)

                // Action pills
                actionPills
                    .padding(.horizontal, LumenTheme.Spacing.xl)
                    .padding(.bottom, LumenTheme.Spacing.xl)
            }
        }
        .sheet(isPresented: $showChapters) {
            ChaptersSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showBookmarks) {
            BookmarksSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSleepTimer) {
            SleepTimerSheet()
                .presentationDetents([.height(320)])
                .presentationDragIndicator(.visible)
        }
        .confirmationDialog("Velocidad", isPresented: $showSpeedMenu, titleVisibility: .visible) {
            ForEach(playerManager.availablePlaybackRates, id: \.self) { rate in
                Button("\(rate, specifier: "%.2g")×") {
                    playerManager.setPlaybackRate(rate)
                }
            }
        }
        .alert("Nuevo marcador", isPresented: Binding(
            get: { showBookmarks && newBookmarkTitle.isEmpty && playerManager.bookmarks.isEmpty },
            set: { _ in }
        )) {
            TextField("Título (opcional)", text: $newBookmarkTitle)
            Button("Guardar") {
                Task { await playerManager.addBookmark(title: newBookmarkTitle.isEmpty ? nil : newBookmarkTitle) }
                newBookmarkTitle = ""
            }
            Button("Cancelar", role: .cancel) { newBookmarkTitle = "" }
        } message: {
            Text("Añade un marcador en la posición actual: \(formatTime(playerManager.currentTime))")
        }
        .onAppear {
            playerManager.isPresentedFullScreen = true
        }
        .onDisappear {
            playerManager.isPresentedFullScreen = false
        }
    }

    // MARK: - Subviews

    private var topBar: some View {
        HStack {
            // Drag indicator
            Capsule()
                .fill(LumenTheme.Colors.separator)
                .frame(width: 36, height: 5)
                .padding(.top, 8)

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Cerrar reproductor")
        }
        .padding(.horizontal, LumenTheme.Spacing.lg)
    }

    private var coverSection: some View {
        ZStack {
            if let coverURL = playerManager.currentAudiobook?.coverURL {
                AsyncImage(url: coverURL) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        placeholderCover
                    }
                }
            } else {
                placeholderCover
            }
        }
        .frame(width: 280, height: 280)
        .clipShape(RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LumenTheme.Radius.large, style: .continuous)
                .stroke(LumenTheme.Colors.separator, lineWidth: 1)
        }
        .shadow(color: LumenTheme.Colors.accent.opacity(0.25), radius: 30, y: 18)
        .accessibilityHidden(true)
    }

    private var placeholderCover: some View {
        ZStack {
            LumenTheme.Colors.elevatedSurface
            Image(systemName: "headphones")
                .font(.system(size: 60, weight: .semibold))
                .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.5))
        }
    }

    private var infoSection: some View {
        VStack(spacing: LumenTheme.Spacing.xs) {
            if let chapter = playerManager.currentChapter {
                Text("CAPÍTULO ACTUAL")
                    .font(.caption.weight(.bold))
                    .tracking(1.5)
                    .foregroundStyle(LumenTheme.Colors.accent)
                Text(chapter.title)
                    .font(.system(.title3, design: .rounded, weight: .semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }

            Text(playerManager.currentAudiobook?.title ?? "")
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            if let author = playerManager.currentAudiobook?.author, !author.isEmpty {
                Text(author)
                    .font(.headline)
                    .foregroundStyle(LumenTheme.Colors.secondaryText)
            } else if let narrator = playerManager.currentAudiobook?.narrator, !narrator.isEmpty {
                Text("Narrado por \(narrator)")
                    .font(.subheadline)
                    .foregroundStyle(LumenTheme.Colors.secondaryText.opacity(0.85))
            }
        }
    }

    private var progressSection: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            // Chapter progress
            if let chapter = playerManager.currentChapter,
               playerManager.session != nil {
                VStack(spacing: LumenTheme.Spacing.xs) {
                    HStack {
                        Text("Capítulo")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                        Spacer()
                        Text(formatTime(playerManager.currentTime - chapter.startSeconds))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                        Text(" / ")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(LumenTheme.Colors.secondaryText)
                        Text(formatTime(chapter.duration))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                    }

                    ChapterProgressSlider(
                        chapter: chapter,
                        currentTime: playerManager.currentTime,
                        onSeek: { chapterTime in
                            let globalTime = chapter.startSeconds + chapterTime
                            playerManager.seek(to: globalTime)
                        }
                    )
                }
            }

            // Book progress
            VStack(spacing: LumenTheme.Spacing.xs) {
                HStack {
                    Text("Progreso total")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    Spacer()
                    Text(formatTime(playerManager.currentTime))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                    Text(" / ")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(LumenTheme.Colors.secondaryText)
                    Text(formatTime(playerManager.duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(LumenTheme.Colors.primaryText)
                }

                BookProgressSlider(
                    currentTime: playerManager.currentTime,
                    duration: playerManager.duration,
                    chapters: playerManager.chapters,
                    onSeek: { globalTime in
                        playerManager.seek(to: globalTime)
                    }
                )
            }
        }
    }

    private var transportControls: some View {
        HStack(spacing: LumenTheme.Spacing.xl) {
            // 15s back
            Button {
                playerManager.skipBackward(15)
            } label: {
                Image(systemName: "gobackward.15")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .frame(width: 60, height: 60)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Retroceder 15 segundos")

            // Play/Pause
            Button {
                playerManager.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(LumenTheme.Colors.accent)
                        .frame(width: 80, height: 80)
                    Image(systemName: playerManager.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(LumenTheme.Colors.onAccent)
                        .offset(x: playerManager.isPlaying ? 0 : 2)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playerManager.isPlaying ? "Pausar" : "Reproducir")
            .sensoryFeedback(.impact, trigger: playerManager.isPlaying)

            // 30s forward
            Button {
                playerManager.skipForward(30)
            } label: {
                Image(systemName: "goforward.30")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(LumenTheme.Colors.primaryText)
                    .frame(width: 60, height: 60)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Adelantar 30 segundos")
        }
    }

    private var actionPills: some View {
        HStack(spacing: LumenTheme.Spacing.md) {
            // Speed
            ActionPill(
                icon: "speedometer",
                title: String(format: "%.2g×", playerManager.playbackRate),
                action: { showSpeedMenu = true }
            )

            // Chapters
            ActionPill(
                icon: "list.bullet",
                title: "Capítulos",
                badge: playerManager.chapters.count > 0 ? "\(playerManager.chapters.count)" : nil,
                action: { showChapters = true }
            )

            // Bookmarks
            ActionPill(
                icon: "bookmark",
                title: "Marcadores",
                badge: playerManager.bookmarks.count > 0 ? "\(playerManager.bookmarks.count)" : nil,
                action: { showBookmarks = true }
            )

            // Sleep Timer
            ActionPill(
                icon: sleepTimerIcon,
                title: sleepTimerTitle,
                isActive: playerManager.sleepTimerRemainingSeconds != nil,
                action: { showSleepTimer = true }
            )
        }
    }

    private var sleepTimerIcon: String {
        guard let remaining = playerManager.sleepTimerRemainingSeconds else { return "moon" }
        return remaining <= 600 ? "moon.zzz.fill" : "moon.fill"
    }

    private var sleepTimerTitle: String {
        guard let remaining = playerManager.sleepTimerRemainingSeconds else { return "Sleep" }
        let minutes = remaining / 60
        let seconds = remaining % 60
        return seconds > 0 ? "\(minutes):\(String(format: "%02d", seconds))" : "\(minutes)m"
    }

    // MARK: - Helpers

    private func formatTime(_ seconds: Double) -> String {
        let totalSeconds = Int(seconds.rounded())
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

// MARK: - Chapter Progress Slider

private struct ChapterProgressSlider: View {
    let chapter: AudiobookChapter
    let currentTime: Double
    let onSeek: (Double) -> Void

    @State private var isDragging = false
    @State private var dragTime: Double = 0

    private var progress: Double {
        let chapterTime = isDragging ? dragTime : (currentTime - chapter.startSeconds)
        return max(0, min(1, chapterTime / chapter.duration))
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 4)

                // Progress
                Capsule()
                    .fill(LumenTheme.Colors.accent)
                    .frame(width: progress * width, height: 4)

                // Thumb
                Circle()
                    .fill(LumenTheme.Colors.accent)
                    .frame(width: 16, height: 16)
                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                    .offset(x: progress * width - 8)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        let localProgress = max(0, min(1, value.location.x / width))
                        dragTime = localProgress * chapter.duration
                    }
                    .onEnded { _ in
                        onSeek(dragTime)
                        isDragging = false
                    }
            )
        }
        .frame(height: 16)
        .accessibilityLabel("Progreso del capítulo")
        .accessibilityValue("\(Int(progress * 100)) por ciento")
        .accessibilityAdjustableAction { direction in
            let step = chapter.duration * 0.05
            let newTime = (isDragging ? dragTime : (currentTime - chapter.startSeconds)) + (direction == .increment ? step : -step)
            onSeek(max(0, min(chapter.duration, newTime)))
        }
    }
}

// MARK: - Book Progress Slider

private struct BookProgressSlider: View {
    let currentTime: Double
    let duration: Double
    let chapters: [AudiobookChapter]
    let onSeek: (Double) -> Void

    @State private var isDragging = false
    @State private var dragTime: Double = 0

    private var progress: Double {
        let time = isDragging ? dragTime : currentTime
        return duration > 0 ? max(0, min(1, time / duration)) : 0
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(Color.white.opacity(0.22))
                    .frame(height: 6)

                // Chapter markers
                ForEach(chapters) { chapter in
                    let chapterProgress = duration > 0 ? chapter.startSeconds / duration : 0
                    let markerWidth = max(2, width * 0.003)
                    Capsule()
                        .fill(LumenTheme.Colors.accent.opacity(0.5))
                        .frame(width: markerWidth, height: 10)
                        .offset(x: chapterProgress * width - markerWidth / 2)
                }

                // Progress
                Capsule()
                    .fill(LumenTheme.Colors.accent)
                    .frame(width: progress * width, height: 6)

                // Thumb
                Circle()
                    .fill(LumenTheme.Colors.accent)
                    .frame(width: 20, height: 20)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                    .overlay {
                        Circle()
                            .stroke(Color.white.opacity(0.3), lineWidth: 2)
                    }
                    .offset(x: progress * width - 10)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        isDragging = true
                        let localProgress = max(0, min(1, value.location.x / width))
                        dragTime = localProgress * duration
                    }
                    .onEnded { _ in
                        onSeek(dragTime)
                        isDragging = false
                    }
            )
        }
        .frame(height: 24)
        .accessibilityLabel("Progreso total del audiolibro")
        .accessibilityValue("\(Int(progress * 100)) por ciento")
        .accessibilityAdjustableAction { direction in
            let step = duration * 0.02
            let newTime = (isDragging ? dragTime : currentTime) + (direction == .increment ? step : -step)
            onSeek(max(0, min(duration, newTime)))
        }
    }
}

// MARK: - Action Pill

private struct ActionPill: View {
    let icon: String
    let title: String
    var badge: String? = nil
    var isActive: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(title)
                    .font(.subheadline.weight(.semibold))
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(LumenTheme.Colors.accent))
                        .foregroundStyle(LumenTheme.Colors.onAccent)
                }
            }
            .foregroundStyle(isActive ? LumenTheme.Colors.onAccent : LumenTheme.Colors.primaryText)
            .padding(.horizontal, LumenTheme.Spacing.md)
            .padding(.vertical, LumenTheme.Spacing.sm)
            .background {
                if isActive {
                    Capsule().fill(LumenTheme.Colors.accent)
                } else {
                    Capsule().fill(LumenTheme.Colors.elevatedSurface)
                }
            }
            .overlay {
                if !isActive {
                    Capsule().stroke(LumenTheme.Colors.separator, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isActive)
    }
}

// MARK: - Chapters Sheet

private struct ChaptersSheet: View {
    @Environment(AudiobookPlayerManager.self) private var playerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(playerManager.chapters) { chapter in
                    Button {
                        playerManager.selectChapter(chapter)
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(chapter.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(LumenTheme.Colors.primaryText)
                                Text(formatTime(chapter.startSeconds) + " – " + formatTime(chapter.endSeconds))
                                    .font(.caption)
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                            }
                            Spacer()
                            if playerManager.currentChapter?.id == chapter.id {
                                Image(systemName: "play.fill")
                                    .foregroundStyle(LumenTheme.Colors.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(LumenTheme.Colors.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Capítulos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(LumenTheme.Colors.accent)
                }
            }
        }
        .presentationBackground(LumenTheme.Colors.background)
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Bookmarks Sheet

private struct BookmarksSheet: View {
    @Environment(AudiobookPlayerManager.self) private var playerManager
    @Environment(\.dismiss) private var dismiss

    @State private var showAddBookmark = false
    @State private var newBookmarkTitle = ""

    var body: some View {
        NavigationStack {
            List {
                if playerManager.bookmarks.isEmpty {
                    ContentUnavailableView(
                        "Sin marcadores",
                        systemImage: "bookmark",
                        description: Text("Toca el botón + para añadir un marcador en la posición actual")
                    )
                    .listRowBackground(LumenTheme.Colors.surface)
                } else {
                    ForEach(playerManager.bookmarks) { bookmark in
                        Button {
                            playerManager.seek(to: bookmark.timeSeconds)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(bookmark.title.isEmpty ? "Marcador" : bookmark.title)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(LumenTheme.Colors.primaryText)
                                    Text(formatTime(bookmark.timeSeconds))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(LumenTheme.Colors.accent)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(LumenTheme.Colors.secondaryText)
                            }
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(LumenTheme.Colors.surface)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await playerManager.deleteBookmark(bookmark) }
                            } label: {
                                Label("Eliminar", systemImage: "trash")
                            }
                        }
                    }
                }

                // Add bookmark button row
                Button {
                    showAddBookmark = true
                } label: {
                    HStack {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(LumenTheme.Colors.accent)
                        Text("Añadir marcador en \(formatTime(playerManager.currentTime))")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                    }
                }
                .buttonStyle(.plain)
                .listRowBackground(LumenTheme.Colors.surface)
            }
            .scrollContentBackground(.hidden)
            .background(LumenTheme.Colors.background)
            .navigationTitle("Marcadores")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Cerrar") { dismiss() }
                        .foregroundStyle(LumenTheme.Colors.accent)
                }
            }
        }
        .presentationBackground(LumenTheme.Colors.background)
        .alert("Nuevo marcador", isPresented: $showAddBookmark) {
            TextField("Título (opcional)", text: $newBookmarkTitle)
            Button("Guardar") {
                Task { await playerManager.addBookmark(title: newBookmarkTitle.isEmpty ? nil : newBookmarkTitle) }
                newBookmarkTitle = ""
            }
            Button("Cancelar", role: .cancel) { newBookmarkTitle = "" }
        }
    }

    private func formatTime(_ seconds: Double) -> String {
        let total = Int(seconds.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

// MARK: - Sleep Timer Sheet

private struct SleepTimerSheet: View {
    @Environment(AudiobookPlayerManager.self) private var playerManager
    @Environment(\.dismiss) private var dismiss

    private let options: [(label: String, minutes: Int?)] = [
        ("Apagado", nil),
        ("15 minutos", 15),
        ("30 minutos", 30),
        ("45 minutos", 45),
        ("60 minutos", 60),
        ("Fin del capítulo", -1) // Special value
    ]

    var body: some View {
        VStack(spacing: LumenTheme.Spacing.md) {
            Text("Temporizador de apagado")
                .font(LumenTheme.Typography.sectionTitle)
                .foregroundStyle(LumenTheme.Colors.primaryText)
                .padding(.top, LumenTheme.Spacing.md)

            ForEach(options, id: \.label) { option in
                let isSelected = selectedOption == option.minutes
                Button {
                    handleSelection(option.minutes)
                    dismiss()
                } label: {
                    HStack {
                        Text(option.label)
                            .font(.body.weight(.medium))
                            .foregroundStyle(LumenTheme.Colors.primaryText)
                        Spacer()
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(LumenTheme.Colors.accent)
                        }
                    }
                    .padding(LumenTheme.Spacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .fill(isSelected ? LumenTheme.Colors.accent.opacity(0.15) : LumenTheme.Colors.surface)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: LumenTheme.Radius.medium, style: .continuous)
                            .stroke(isSelected ? LumenTheme.Colors.accent : LumenTheme.Colors.separator, lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
            }

            Spacer()
        }
        .padding(LumenTheme.Spacing.lg)
        .background(LumenTheme.Colors.background)
    }

    private var selectedOption: Int? {
        guard let remaining = playerManager.sleepTimerRemainingSeconds else { return nil }
        if remaining == -1 { return -1 } // End of chapter (not implemented in options directly)
        return remaining / 60
    }

    private func handleSelection(_ minutes: Int?) {
        if let minutes = minutes {
            if minutes == -1 {
                // End of chapter - calculate time to next chapter end
                if let chapter = playerManager.currentChapter {
                    let timeRemaining = chapter.endSeconds - playerManager.currentTime
                    playerManager.setSleepTimer(minutes: max(1, Int((timeRemaining / 60).rounded(.up))))
                }
            } else {
                playerManager.setSleepTimer(minutes: minutes)
            }
        } else {
            playerManager.cancelSleepTimer()
        }
    }
}