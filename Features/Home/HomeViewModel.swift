import Foundation

/// 首页频道筛选条件,参数映射对齐安卓 `HomeListFragment.getRoomList`。
enum HomeFilter: Equatable {
    /// 关注:`status=1`(后端按关注关系过滤)。
    case follow
    /// 推荐:`type=1`。
    case recommend
    /// 派对:`directTypeId`(2 音频 / 3 小窝 / 4 KTV)。
    case party(roomTypeId: String)
    /// 后端 `directTags/list` 下发的其他标签:`directTagsId`。
    case tag(id: String)

    var parameters: [String: String] {
        switch self {
        case .follow:
            return ["status": "1"]
        case .recommend:
            return ["type": "1"]
        case let .party(roomTypeId):
            return ["directTypeId": roomTypeId]
        case let .tag(id):
            return ["directTagsId": id]
        }
    }
}

/// 首页顶部分类(安卓 `HomeRecommendFragment` 固定前三个 + 后端标签)。
struct HomeChannel: Equatable {
    let id: String
    let title: String
    let filter: HomeFilter

    static let follow = HomeChannel(id: "-2", title: "关注", filter: .follow)
    static let recommend = HomeChannel(id: "-1", title: "推荐", filter: .recommend)
    static let party = HomeChannel(id: "-3", title: "派对", filter: .party(roomTypeId: "2"))

    /// 安卓固定插入的三个频道。
    static var fixed: [HomeChannel] { [follow, recommend, party] }

    /// 把 `direct/directTags/list` 的 `zb_direct_tags`(`id / tagsTitle`)转成频道。
    static func fromTags(_ items: [[String: Any]]) -> [HomeChannel] {
        var result: [HomeChannel] = []
        var seen = Set<String>()
        for item in items {
            let id: String
            if let value = item["id"] as? String {
                id = value
            } else if let value = item["id"] as? NSNumber {
                id = value.stringValue
            } else {
                continue
            }
            guard !id.isEmpty, !["-1", "-2", "-3"].contains(id), !seen.contains(id) else { continue }
            let title = (item["tagsTitle"] as? String)
                ?? (item["name"] as? String)
                ?? (item["title"] as? String)
                ?? ""
            guard !title.isEmpty else { continue }
            seen.insert(id)
            result.append(HomeChannel(id: id, title: title, filter: .tag(id: id)))
        }
        return result
    }
}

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
        // 两个位置任一失败不影响另一个;都失败才向上抛。
        var one: [[String: Any]] = []
        var six: [[String: Any]] = []
        var firstError: Error?
        do {
            one = try await fetchBannerPlace(1)
        } catch {
            firstError = error
        }
        do {
            six = try await fetchBannerPlace(6)
        } catch {
            firstError = firstError ?? error
        }
        if one.isEmpty && six.isEmpty, let firstError {
            throw firstError
        }
        return mergeBanners(one + six)
    }

    /// 合并两个位置下发的轮播并按 id 去重(对齐安卓 `applyMergedBanner`)。
    nonisolated static func mergeBanners(_ items: [[String: Any]]) -> [[String: Any]] {
        var seen = Set<String>()
        var merged: [[String: Any]] = []
        for item in items {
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

    /// 首页频道列表:固定「关注 / 推荐 / 派对」+ 后端标签。
    /// 标签接口需要登录;未登录或失败时只返回前三个频道。
    static func fetchChannels() async -> [HomeChannel] {
        do {
            let payload = try await APIClient.shared.request(
                Endpoint(path: API.Live.tags,
                         method: .get,
                         parameters: Endpoint.params(("pageNum", 1), ("pageSize", 99))),
                as: JSONArrayPayload.self
            )
            return HomeChannel.fixed + HomeChannel.fromTags(payload.items.map(\.raw))
        } catch {
            Log.warn("首页标签拉取失败: \((error as? LocalizedError)?.errorDescription ?? "")")
            return HomeChannel.fixed
        }
    }

    private(set) var filter: HomeFilter = .recommend

    /// 当前频道。切换频道后重新拉第一页;并发请求用 `requestVersion` 丢弃过期结果。
    func reload(filter: HomeFilter? = nil) async {
        if let filter { self.filter = filter }
        pageNum = 1
        await load(isRefresh: true)
    }

    func loadMore() async {
        guard case .loaded = state, !isLoading else { return }
        pageNum += 1
        await load(isRefresh: false)
    }

    private var requestVersion = 0

    private func load(isRefresh: Bool) async {
        requestVersion += 1
        let version = requestVersion
        isLoading = true
        defer {
            if version == requestVersion { isLoading = false }
        }

        if isRefresh { state = .loading }

        let currentFilter = filter
        let endpoint = Endpoint(
            path: API.Live.roomList,
            parameters: Endpoint.params(
                ("pageNum", isRefresh ? 1 : pageNum),
                ("pageSize", pageSize)
            ).merging(currentFilter.parameters) { _, new in new },
            // 首页列表在不再登录接口白名单里,未登录会被拦。P0 允许未登录先看空列表。
            requiresAuth: AuthManager.shared.isLoggedIn
        )

        do {
            let page = try await APIClient.shared.request(endpoint, as: PageResult<JSONObject>.self)
            guard version == requestVersion else { return }
            let items = page.items.map(RoomSummary.init)

            if isRefresh {
                state = .loaded(items)
            } else {
                state = .loaded(rooms + items)
            }
            Log.net("首页房间数 =\(items.count) total=\(page.count)")
        } catch {
            guard version == requestVersion else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if isRefresh {
                state = .failed(message)
            } else {
                pageNum = max(1, pageNum - 1)
            }
        }
    }
}
