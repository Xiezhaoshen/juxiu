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
