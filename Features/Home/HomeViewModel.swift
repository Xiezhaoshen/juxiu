import Foundation

/// 首页数据源。
///
/// 只负责「取数据 + 暴露状态」,不碰 UI。
/// Android 端把请求、解析、Adapter、下拉刷新全塞在 `HomeListFragment`(千行级),
/// 是后面维护困难的直接原因。
@MainActor
final class HomeViewModel {

    enum State {
        case idle
        case loading
        case loaded([RoomSummary])
        case failed(String)
    }

    private(set) var state: State = .idle {
        didSet { onChange?(state) }
    }

    var onChange: ((State) -> Void)?

    private var pageNum = 1
    private let pageSize = 20
    private var isLoading = false

    var rooms: [RoomSummary] {
        if case let .loaded(rooms) = state { return rooms }
        return []
    }

    /// 首页轮播图。
    ///
    /// 后端 `banner/list` 目前返回空数组(运营还没配图),所以调用方要能容忍空。
    static func fetchBanners() async throws -> [[String: Any]] {
        // 安卓首页轮播取 place=1(关注/推荐)与 place=6(其他标签),合并去重。
        // 不传 place 时线上返回空数组 —— 之前首页一直看不到轮播就是这个原因。
        async let placeOne = fetchBannerPlace(1)
        async let placeSix = fetchBannerPlace(6)
        let (one, six) = try await (placeOne, placeSix)
        var seen = Set<String>()
        var merged: [[String: Any]] = []
        for item in one + six {
            let id = String(describing: item["id"] ?? UUID().uuidString)
            guard !seen.contains(id) else { continue }
            seen.insert(id)
            merged.append(item)
        }
        return merged
    }

    private static func fetchBannerPlace(_ place: Int) async throws -> [[String: Any]] {
        let payload = try await APIClient.shared.request(
            Endpoint(
                path: API.Live.banners,
                method: .get,
                parameters: Endpoint.params(("place", place)),
                requiresAuth: false
            ),
            as: JSONArrayPayload.self
        )
        return payload.items.map(\.raw)
    }

    /// 首页分类标签。
    ///
    /// 后端 `direct/directTags/list` 的 `data` 是**数组**(实测 3 项),
    /// 每项有 `tagsTitle`。拿不到就返回空,由调用方决定只显示「推荐」。
    static func fetchTags() async throws -> [[String: Any]] {
        let payload = try await APIClient.shared.request(
            Endpoint(path: API.Live.tags, method: .get),
            as: JSONArrayPayload.self
        )
        return payload.items.map(\.raw)
    }

    func reload() async {
        pageNum = 1
        await load(isRefresh: true)
    }

    func loadMore() async {
        guard case .loaded = state else { return }
        pageNum += 1
        await load(isRefresh: false)
    }

    private func load(isRefresh: Bool) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        if isRefresh { state = .loading }

        let endpoint = Endpoint(
            path: API.Live.roomList,
            parameters: Endpoint.params(
                ("pageNum", isRefresh ? 1 : pageNum),
                ("pageSize", pageSize),
                ("type", 1)
            ),
            // 首页列表在不再登录接口白名单里,未登录会被拦。P0 允许未登录先看空列表。
            requiresAuth: AuthManager.shared.isLoggedIn
        )

        do {
            let page = try await APIClient.shared.request(endpoint, as: PageResult<JSONObject>.self)
            let items = page.items.map(RoomSummary.init)

            if isRefresh {
                state = .loaded(items)
            } else {
                state = .loaded(rooms + items)
            }
            Log.net("首页房间数 =\(items.count) total=\(page.count)")
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if isRefresh {
                state = .failed(message)
            } else {
                pageNum = max(1, pageNum - 1)
            }
        }
    }
}
