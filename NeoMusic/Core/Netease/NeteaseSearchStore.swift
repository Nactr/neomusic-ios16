import Foundation

@MainActor
final class NeteaseSearchStore: ObservableObject {
    struct Request: Hashable, Sendable { let query: String; let kind: NeteaseSearchKind }
    @Published private(set) var request: Request?
    @Published private(set) var page: NeteaseSearchPage?
    @Published private(set) var suggestions = NeteaseSearchSuggestions(keywords: [], resources: [])
    @Published private(set) var isLoading = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var error: String?
    @Published private(set) var moreError: String?
    @Published private(set) var suggestionError: String?
    @Published private(set) var history: [String] = []
    @Published private(set) var categories: [NeteaseSearchCategory] = []
    @Published private(set) var isLoadingCategories = false
    @Published private(set) var categoriesError: String?
    @Published private(set) var category: String?
    @Published private(set) var categoryPage: NeteaseSearchPage?
    @Published private(set) var isLoadingCategory = false
    @Published private(set) var isLoadingMoreCategory = false
    @Published private(set) var categoryError: String?
    @Published private(set) var categoryMoreError: String?
    @Published private(set) var sessionID = UUID()
    var sessionOwnerID: String? { owner == "guest" ? nil : owner }
    var isChangingSession: Bool { sessionTask != nil }
    var onArtworkChange: ((Set<URL>) -> Void)?
    private let artworkLoader: ScopedArtworkLoader
    private let client: NeteaseSearchClient
    private let defaults: UserDefaults
    private var owner = "guest"
    private var credential: NeteaseCredential?
    let sessionScope = NeteaseSessionScope()
    private let compatForwarding = CompatObservation()
    private var generation: UUID { sessionScope.revision }
    @Published private var sessionTask: Task<Void, Never>?
    private var searchID = UUID()
    private var suggestionID = UUID()
    private var searchTask: Task<Void, Never>?
    private var suggestionTask: Task<Void, Never>?
    private var categoriesTask: Task<Void, Never>?
    private var categoryTask: Task<Void, Never>?
    private var categoryID = UUID()
    private var categoryCache: [String: NeteaseSearchPage] = [:]
    private var cache: [Request: NeteaseSearchPage] = [:]
    init(client: NeteaseSearchClient = .init(), defaults: UserDefaults = .standard,
         artworkCache: NeteaseArtworkCache = .shared) {
        self.client = client; self.defaults = defaults
        artworkLoader = ScopedArtworkLoader(cache: artworkCache, session: sessionScope)
        history = defaults.stringArray(forKey: AppDefaultsKey.onlineSearchHistory(owner: "guest")) ?? []
        artworkLoader.scope = { [weak self] in
            guard let self, sessionTask == nil else { return nil }
            return owner == "guest" ? "public" : owner
        }
        artworkLoader.isReady = { [weak self] in self?.sessionTask == nil }
        artworkLoader.onChange = { [weak self] in self?.onArtworkChange?($0) }
        compatForwarding.forward(to: objectWillChange, from: [sessionScope.objectWillChange])
    }
    func activate(_ session: NeteaseSavedSession?) async {
        await setSession(owner: session?.profile.userID, credential: session?.credential)
    }
    func setSession(owner: Int64?, credential: NeteaseCredential?) async {
        guard !Task.isCancelled else { return }
        let nextOwner = owner.map(String.init) ?? "guest"
        guard sessionTask != nil || self.owner != nextOwner || self.credential != credential else { return }
        let generation = sessionScope.advance()
        let previousSession = sessionTask
        previousSession?.cancel()
        var pending = SessionTaskBag()
        artworkLoader.takePending(into: &pending)
        let drain = sessionScope.cancelAndDrain(pending)
        searchTask = nil; suggestionTask = nil; categoriesTask = nil; categoryTask = nil
        let work = Task { [self] in
            defer {
                if self.generation == generation {
                    sessionTask = nil
                    isLoading = false; isLoadingMore = false; isLoadingCategories = false
                    isLoadingCategory = false; isLoadingMoreCategory = false
                    artworkLoader.flushPending()
                }
            }
            await previousSession?.value
            await drain.value
            guard self.generation == generation, !Task.isCancelled else { return }
            self.owner = nextOwner; self.credential = credential
            request = nil; page = nil; cache = [:]; isLoading = false; isLoadingMore = false
            suggestions = .init(keywords: [], resources: []); error = nil; moreError = nil; suggestionError = nil
            history = defaults.stringArray(forKey: historyKey) ?? []
            categories = []; categoriesError = nil; isLoadingCategories = false
            category = nil; categoryPage = nil; categoryCache = [:]
            isLoadingCategory = false; isLoadingMoreCategory = false; categoryError = nil; categoryMoreError = nil
            sessionID = generation
        }
        sessionTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
    }
    private func waitForSession() async -> Bool {
        guard !Task.isCancelled else { return false }
        let generation = generation
        await sessionTask?.value
        return self.generation == generation && sessionTask == nil && !Task.isCancelled
    }
    func cancelQuery() async {
        searchID = UUID(); suggestionID = UUID()
        let previous = [searchTask, suggestionTask].compactMap { $0 }
        searchTask = nil; suggestionTask = nil
        previous.forEach { $0.cancel() }
        isLoading = false; isLoadingMore = false
        suggestions = .init(keywords: [], resources: []); suggestionError = nil
        for task in previous { await task.value }
    }
    func cachedArtwork(_ remote: URL) -> URL? { artworkLoader.cachedURL(remote) }
    func cachedArtworkFile(_ remote: URL) async -> URL? { await artworkLoader.cachedFile(remote) }
    func requestArtwork(_ remote: URL) { artworkLoader.request([remote], demand: .foreground) }
    private func prefetchArtwork(in page: NeteaseSearchPage) {
        var urls: [URL] = []
        urls.reserveCapacity(NeteaseArtworkPrefetch.searchResults)
        for group in page.groups {
            for item in group.items {
                if let url = item.artworkURL {
                    urls.append(url)
                    if urls.count >= NeteaseArtworkPrefetch.searchResults { break }
                }
            }
            if urls.count >= NeteaseArtworkPrefetch.searchResults { break }
        }
        guard !urls.isEmpty else { return }
        artworkLoader.request(urls, notifyCached: false, demand: .prefetch)
    }
    func recent() -> [String] {
        guard sessionTask == nil else { return [] }
        return defaults.stringArray(forKey: historyKey) ?? []
    }
    func record(_ query: String) {
        guard sessionTask == nil else { return }
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        let updated = Array(([value] + recent().filter { $0 != value }).prefix(20))
        defaults.set(updated, forKey: historyKey)
        history = updated
    }
    func removeHistory(_ query: String?) {
        guard sessionTask == nil else { return }
        let updated = query.map { word in recent().filter { $0 != word } } ?? []
        defaults.set(updated, forKey: historyKey)
        history = updated
    }
    private var historyKey: String { AppDefaultsKey.onlineSearchHistory(owner: owner) }

    func loadCategories(force: Bool = false) async {
        guard await waitForSession() else { return }
        if let categoriesTask { await categoriesTask.value; return }
        guard force || categories.isEmpty else { return }
        let generation = generation, credential = credential
        isLoadingCategories = true; categoriesError = nil
        let work = sessionScope.task { [self] in
            defer { if self.generation == generation { isLoadingCategories = false } }
            do {
                let values = try await client.categories(credential: credential)
                guard !Task.isCancelled, self.generation == generation else { return }
                categories = values
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.generation == generation else { return }
                sessionScope.report(error, revision: generation, signedIn: credential != nil)
                categoriesError = error.localizedDescription
            }
        }
        categoriesTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if self.generation == generation { categoriesTask = nil }
    }

    func openCategory(_ name: String, force: Bool = false) async {
        guard await waitForSession(), !Task.isCancelled else { return }
        if !force, category == name, let categoryTask { await categoryTask.value; return }
        let id = UUID(); categoryID = id
        let enteredGeneration = generation
        let previous = categoryTask; previous?.cancel(); categoryTask = nil
        await previous?.value
        guard categoryID == id, generation == enteredGeneration else { return }
        guard !Task.isCancelled else {
            isLoadingCategory = false
            isLoadingMoreCategory = false
            return
        }
        if category != name { categoryPage = nil }
        category = name; categoryError = nil; categoryMoreError = nil; isLoadingMoreCategory = false
        if !force, let cached = categoryCache[name] { categoryPage = cached; isLoadingCategory = false; prefetchArtwork(in: cached); return }
        let generation = generation, credential = credential
        isLoadingCategory = true
        let work = sessionScope.task { [self] in
            defer { if self.generation == generation, categoryID == id { isLoadingCategory = false } }
            do {
                let result = try await client.playlists(category: name, credential: credential)
                guard !Task.isCancelled, self.generation == generation, categoryID == id else { return }
                categoryPage = result; categoryCache[name] = result
                prefetchArtwork(in: result)
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.generation == generation, categoryID == id else { return }
                sessionScope.report(error, revision: generation, signedIn: credential != nil)
                categoryError = error.localizedDescription
            }
        }
        categoryTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if categoryID == id { categoryTask = nil }
    }

    func loadMoreCategory() async {
        guard await waitForSession() else { return }
        guard categoryTask == nil, let category, let old = categoryPage, old.hasMore else { return }
        let id = UUID(); categoryID = id
        let generation = generation, credential = credential
        isLoadingMoreCategory = true; categoryMoreError = nil
        let work = sessionScope.task { [self] in
            defer { if self.generation == generation, categoryID == id { isLoadingMoreCategory = false } }
            do {
                let incoming = try await client.playlists(category: category, offset: old.nextOffset, credential: credential)
                guard !Task.isCancelled, self.generation == generation, categoryID == id else { return }
                let result = Self.merging(old, incoming)
                categoryPage = result; categoryCache[category] = result
                prefetchArtwork(in: incoming)
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.generation == generation, categoryID == id else { return }
                sessionScope.report(error, revision: generation, signedIn: credential != nil)
                categoryMoreError = error.localizedDescription
            }
        }
        categoryTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if categoryID == id { categoryTask = nil }
    }

    func suggest(_ query: String) async {
        guard await waitForSession() else { return }
        let id = UUID(); suggestionID = id
        let enteredGeneration = generation
        let previous = suggestionTask; previous?.cancel(); suggestionTask = nil
        await previous?.value
        guard suggestionID == id, generation == enteredGeneration, !Task.isCancelled else { return }
        suggestions = .init(keywords: [], resources: []); suggestionError = nil
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        let generation = generation, credential = credential
        let work = sessionScope.task { [self] in
            do {
                try await Task.sleep(for: .milliseconds(300))
                let result = try await client.suggestions(query, credential: credential,
                    onAuthenticationRequired: sessionScope.authenticationHandler(signedIn: credential != nil))
                guard !Task.isCancelled, self.generation == generation, suggestionID == id else { return }
                suggestions = result
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.generation == generation, suggestionID == id else { return }
                sessionScope.report(error, revision: generation, signedIn: credential != nil)
                suggestionError = error.localizedDescription
            }
        }
        suggestionTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if suggestionID == id { suggestionTask = nil }
    }

    func search(_ query: String, kind: NeteaseSearchKind, force: Bool = false) async {
        guard await waitForSession() else { return }
        let next = Request(query: query.trimmingCharacters(in: .whitespacesAndNewlines), kind: kind)
        if !force, request == next, let searchTask { await searchTask.value; return }
        let id = UUID(); searchID = id
        let enteredGeneration = generation
        let previous = searchTask; previous?.cancel(); searchTask = nil
        suggestionTask?.cancel()
        await previous?.value
        guard searchID == id, generation == enteredGeneration else { return }
        guard !Task.isCancelled else { isLoading = false; isLoadingMore = false; return }
        let changed = request != next
        if request?.query != next.query { cache = [:] }
        request = next; error = nil; moreError = nil; isLoadingMore = false
        guard !next.query.isEmpty else { page = nil; isLoading = false; return }
        if !force, let cached = cache[next] { page = cached; isLoading = false; prefetchArtwork(in: cached); return }
        if changed { page = nil }
        isLoading = true
        let generation = generation, credential = credential
        let work = sessionScope.task { [self] in
            defer { if self.generation == generation, searchID == id { isLoading = false } }
            do {
                let result = try await client.search(next.query, kind: next.kind, credential: credential,
                    onAuthenticationRequired: sessionScope.authenticationHandler(signedIn: credential != nil))
                guard !Task.isCancelled, self.generation == generation, searchID == id else { return }
                page = result; cache[next] = result
                prefetchArtwork(in: result)
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.generation == generation, searchID == id else { return }
                sessionScope.report(error, revision: generation, signedIn: credential != nil)
                self.error = error.localizedDescription
            }
        }
        searchTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if searchID == id { searchTask = nil }
    }

    func loadMore() async {
        guard await waitForSession() else { return }
        guard searchTask == nil, let request, request.kind != .combined, let old = page, old.hasMore else { return }
        let id = UUID(); searchID = id
        let generation = generation, credential = credential
        isLoadingMore = true; moreError = nil
        let work = sessionScope.task { [self] in
            defer { if self.generation == generation, searchID == id { isLoadingMore = false } }
            do {
                let incoming = try await client.search(request.query, kind: request.kind, offset: old.nextOffset, credential: credential,
                    onAuthenticationRequired: sessionScope.authenticationHandler(signedIn: credential != nil))
                guard !Task.isCancelled, self.generation == generation, searchID == id else { return }
                let combined = Self.merging(old, incoming)
                page = combined; cache[request] = combined
                prefetchArtwork(in: incoming)
            } catch is CancellationError { }
            catch {
                guard !Task.isCancelled, self.generation == generation, searchID == id else { return }
                sessionScope.report(error, revision: generation, signedIn: credential != nil)
                moreError = error.localizedDescription
            }
        }
        searchTask = work
        await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
        if searchID == id { searchTask = nil }
    }
    static func merging(_ old: NeteaseSearchPage, _ incoming: NeteaseSearchPage) -> NeteaseSearchPage {
        var groups = old.groups
        var added = 0
        for group in incoming.groups {
            if let index = groups.firstIndex(where: { $0.kind == group.kind }) {
                var seen = Set(groups[index].items.map(\.id))
                let items = group.items.filter { seen.insert($0.id).inserted }
                groups[index].items += items; groups[index].hasMore = group.hasMore; added += items.count
            } else { groups.append(group); added += group.items.count }
        }
        return .init(groups: groups, nextOffset: incoming.nextOffset,
                     hasMore: incoming.hasMore && incoming.nextOffset > old.nextOffset && added > 0)
    }
}
