import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var settingsStore: SettingsStore
    @EnvironmentObject private var libraryStore: LibraryStore

    @State private var query = ""
    @State private var submittedQuery = ""
    @State private var filters = SearchFilters()
    @State private var items: [ContentItem] = []
    @State private var continuation: String?
    @State private var isSearching = false
    @State private var isLoadingMore = false
    @State private var errorMessage: String?
    @State private var suggestions: [String] = []
    @State private var suggestionTask: Task<Void, Never>?
    @State private var showFilters = false
    @State private var linkRoute: Route?
    @State private var generation = 0
    @FocusState private var searchFocused: Bool

    private var options: InnerTubeRequestOptions {
        InnerTubeRequestOptions(language: settingsStore.settings.apiLanguage, region: settingsStore.settings.apiRegion)
    }

    private var displayedItems: [ContentItem] {
        libraryStore.filter(items, settings: settingsStore.settings)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            content
        }
        .navigationTitle("Search")
        .sheet(isPresented: $showFilters) {
            SearchFilterSheet(filters: $filters)
        }
        .navigationDestination(item: $linkRoute) { route in
            RouteView(route: route)
        }
        .onChange(of: query) { _, newValue in
            scheduleSuggestions(newValue)
        }
        .onChange(of: filters) { _, _ in
            if !submittedQuery.isEmpty {
                Task { await runSearch(reset: true) }
            }
        }
        .onDisappear {
            suggestionTask?.cancel()
        }
    }

    // MARK: Search bar

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search YouTube", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .autocorrectionDisabled()
                    .onSubmit { submitSearch() }
                if !query.isEmpty {
                    Button {
                        query = ""
                        suggestions = []
                        searchFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.gray.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Button {
                showFilters = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: filters.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    if filters.activeCount > 0 {
                        Text("\(filters.activeCount)").font(.caption.weight(.bold))
                    }
                }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel("Search filters")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: 1100)
        .frame(maxWidth: .infinity)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if submittedQuery.isEmpty {
            discoveryView
        } else if isSearching && displayedItems.isEmpty {
            ScrollView { LoadingView(text: "Searching…") }
        } else if let errorMessage = errorMessage, displayedItems.isEmpty {
            ScrollView {
                ErrorStateView(message: errorMessage) {
                    Task { await runSearch(reset: true) }
                }
            }
        } else if displayedItems.isEmpty {
            ScrollView {
                EmptyStateView(
                    systemImage: "magnifyingglass",
                    title: "No results",
                    message: "No videos matched “\(submittedQuery)”. Try different keywords or loosen the filters."
                )
            }
        } else {
            resultsView
        }
    }

    @ViewBuilder
    private var discoveryView: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                if !suggestions.isEmpty && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Suggestions")
                        .font(.headline)
                        .padding(.horizontal, 16)
                    VStack(spacing: 0) {
                        ForEach(suggestions, id: \.self) { suggestion in
                            Button {
                                query = suggestion
                                submitSearch()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "magnifyingglass")
                                        .foregroundStyle(.secondary)
                                    Text(suggestion)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    Image(systemName: "arrow.up.left")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 11)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if libraryStore.data.searches.isEmpty {
                        EmptyStateView(
                            systemImage: "magnifyingglass",
                            title: "Search YouTube",
                            message: "Find videos, channels and playlists. You can also paste a YouTube link, a channel handle (@name), a playlist id or a video id here."
                        )
                    } else {
                        HStack {
                            Text("Recent searches").font(.headline)
                            Spacer()
                            Button("Clear") { libraryStore.clearSearches() }
                                .font(.subheadline)
                        }
                        .padding(.horizontal, 16)
                        VStack(spacing: 0) {
                            ForEach(libraryStore.data.searches) { record in
                                HStack(spacing: 12) {
                                    Button {
                                        query = record.query
                                        submitSearch()
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "clock.arrow.circlepath")
                                                .foregroundStyle(.secondary)
                                            Text(record.query)
                                                .foregroundStyle(.primary)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(.vertical, 11)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    Button {
                                        libraryStore.removeSearch(record.id)
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                            .padding(8)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove search")
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    }
                } else {
                    EmptyStateView(
                        systemImage: "return",
                        title: "Press return to search",
                        message: "Searching for “\(query.trimmingCharacters(in: .whitespacesAndNewlines))”. You can also paste a YouTube link here to open it directly."
                    )
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    private var resultsView: some View {
        let visible = displayedItems
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("Results for “\(submittedQuery)”")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if filters.activeCount > 0 {
                        Button("Clear filters") { filters = SearchFilters() }
                            .font(.caption)
                    }
                }
                .padding(.horizontal, 16)

                if isSearching {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 8)
                }

                LazyVGrid(columns: GridMetrics.columns, alignment: .leading, spacing: 20) {
                    ForEach(visible) { item in
                        ContentItemCard(item: item)
                            .onAppear {
                                if item.id == visible.last?.id {
                                    Task { await runSearch(reset: false) }
                                }
                            }
                    }
                }
                .padding(.horizontal, 16)

                if isLoadingMore {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: 1400)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: Actions

    private func scheduleSuggestions(_ text: String) {
        suggestionTask?.cancel()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            suggestions = []
            return
        }
        let requestOptions = options
        suggestionTask = Task {
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }
            let result = (try? await YouTubeAPI.shared.suggestions(query: trimmed, options: requestOptions)) ?? []
            guard !Task.isCancelled else { return }
            if query.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed {
                suggestions = result
            }
        }
    }

    private func submitSearch() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        suggestions = []
        suggestionTask?.cancel()
        if let link = LinkParser.parse(trimmed) {
            linkRoute = Route.from(link)
            return
        }
        if settingsStore.settings.saveSearchHistory {
            libraryStore.addSearch(trimmed)
        }
        query = trimmed
        submittedQuery = trimmed
        searchFocused = false
        Task { await runSearch(reset: true) }
    }

    @MainActor
    private func runSearch(reset: Bool) async {
        if reset {
            generation += 1
            items = []
            continuation = nil
            errorMessage = nil
            isSearching = true
            isLoadingMore = false
        } else {
            guard continuation != nil, !isLoadingMore, !isSearching else { return }
            isLoadingMore = true
        }
        let gen = generation
        let target = submittedQuery
        let activeFilters = filters
        let requestOptions = options
        do {
            let page = try await YouTubeAPI.shared.search(
                query: target,
                filters: activeFilters,
                continuation: reset ? nil : continuation,
                options: requestOptions
            )
            guard gen == generation else { return }
            if reset {
                items = page.items
            } else {
                var seen = Set(items.map { $0.id })
                items.append(contentsOf: page.items.filter { seen.insert($0.id).inserted })
            }
            continuation = page.continuation
            errorMessage = nil
        } catch {
            guard gen == generation else { return }
            if reset || items.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
        if gen == generation {
            isSearching = false
            isLoadingMore = false
        }
    }
}

// MARK: - Filters

struct SearchFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var filters: SearchFilters
    @State private var draft: SearchFilters

    init(filters: Binding<SearchFilters>) {
        _filters = filters
        _draft = State(initialValue: filters.wrappedValue)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sort by") {
                    Picker("Sort", selection: $draft.sort) {
                        Text("Relevance").tag(0)
                        Text("Rating").tag(1)
                        Text("Upload date").tag(2)
                        Text("View count").tag(3)
                    }
                    .pickerStyle(.menu)
                }
                Section("Upload date") {
                    Picker("Upload date", selection: $draft.date) {
                        Text("Any time").tag(0)
                        Text("Last hour").tag(1)
                        Text("Today").tag(2)
                        Text("This week").tag(3)
                        Text("This month").tag(4)
                        Text("This year").tag(5)
                    }
                    .pickerStyle(.menu)
                }
                Section("Type") {
                    Picker("Type", selection: $draft.type) {
                        Text("Any").tag(0)
                        Text("Video").tag(1)
                        Text("Channel").tag(2)
                        Text("Playlist").tag(3)
                        Text("Movie").tag(4)
                    }
                    .pickerStyle(.menu)
                }
                Section("Duration") {
                    Picker("Duration", selection: $draft.duration) {
                        Text("Any").tag(0)
                        Text("Under 4 minutes").tag(1)
                        Text("Over 20 minutes").tag(2)
                        Text("4–20 minutes").tag(3)
                    }
                    .pickerStyle(.menu)
                }
                Section("Features") {
                    Toggle("Live", isOn: $draft.live)
                    Toggle("4K", isOn: $draft.fourK)
                    Toggle("HD", isOn: $draft.hd)
                    Toggle("Subtitles / CC", isOn: $draft.subtitles)
                    Toggle("Creative Commons", isOn: $draft.creativeCommons)
                    Toggle("HDR", isOn: $draft.hdr)
                }
            }
            .navigationTitle("Search filters")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { draft = SearchFilters() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        filters = draft
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        #if os(macOS)
        .frame(width: 440, height: 560)
        #endif
    }
}
