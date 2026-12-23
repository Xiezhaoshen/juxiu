import UIKit

/// 首页:直播房间网格。
///
/// **样式对齐安卓**(`ui-home-current.png`):
/// 深绿渐变背景 + 顶部搜索框 + 分类标签 + 2 列卡片网格。
///
/// 与旧版的区别:旧版是「左图右文」的列表行 + 系统导航栏标题;
/// 安卓是卡片铺满封面 + 叠层徽章,且**没有导航栏**,
/// 顶部由搜索框和分类标签占据。所以这里隐藏了导航栏。
final class HomeViewController: BaseViewController {

    private let viewModel = HomeViewModel()

    private var collectionView: UICollectionView!
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    /// 搜索栏。按安卓 `bg_home_search.xml` 还原:
    /// 横向三段渐变(#0A2119→#081B14→#05140F,82% 不透明)+ 0.7dp 描边 #5ECFB5(40%)
    private let searchBar = GradientView(
        colors: [UIColor(hex: 0x0A2119, alpha: 0.82),
                 UIColor(hex: 0x081B14, alpha: 0.82),
                 UIColor(hex: 0x05140F, alpha: 0.82)],
        start: CGPoint(x: 0, y: 0.5),
        end: CGPoint(x: 1, y: 0.5)
    )
    private let categoryStack = UIStackView()
    private let categoryScroll = UIScrollView()
    /// 分类条的圆角容器(安卓有这层底)
    private var categoryCard: UIView!
    /// 首页轮播图(安卓有,用来放活动公告)。
    /// 后端 `banner/list` 按 place 下发;无数据时高度归零、不占位。
    private let bannerView = UIImageView()
    private var bannerHeight: NSLayoutConstraint?
    private var banners: [[String: Any]] = []
    private var bannerIndex = 0
    private var bannerTimer: Timer?

    /// 首页频道(对齐安卓 `HomeRecommendFragment`):
    /// 固定「关注 / 推荐 / 派对」+ 后端 `directTags/list` 下发的标签。
    private var channels: [HomeChannel] = HomeChannel.fixed
    private var selectedChannelIndex = 1
    /// 「派对」下的房间类型(音频 / 小窝 / KTV),默认音频。
    private let partyRoomTypes: [(id: String, title: String)] = [("2", "音频"), ("3", "小窝"), ("4", "KTV")]
    private var selectedPartyRoomTypeId = "2"
    private let roomTypeBar = UIStackView()
    private var roomTypeBarHeight: NSLayoutConstraint?

    /// 网格:2 列,间距 8,卡片高宽比对齐安卓(约 1.12)
    private lazy var gridLayout: UICollectionViewFlowLayout = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 10, left: 12, bottom: 24, right: 12)
        return layout
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupBackground()
        setupAmbience()
        setupSearchBar()
        setupCategoryBar()
        setupBanner()
        setupGrid()
        bind()
        loadChannels()
        Task { await viewModel.reload() }
    }

    /// 拉后端标签补充频道。失败或未登录时保留固定的三个频道。
    private func loadChannels() {
        guard AuthManager.shared.isLoggedIn else { return }
        Task {
            let list = await HomeViewModel.fetchChannels()
            guard list.count > self.channels.count else { return }
            self.channels = list
            if self.selectedChannelIndex >= list.count { self.selectedChannelIndex = 1 }
            self.rebuildCategoryButtons()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 安卓首页没有导航栏,顶部由搜索框占据
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    // MARK: - UI

    private func setupAmbience() {
        let ambience = AmbienceView()
        ambience.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(ambience)
        view.sendSubviewToBack(ambience)
        NSLayoutConstraint.activate([
            ambience.topAnchor.constraint(equalTo: view.topAnchor),
            ambience.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            ambience.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            ambience.heightAnchor.constraint(equalTo: view.heightAnchor, multiplier: 0.62)
        ])
    }

    private func setupBackground() {
        // 安卓首页背景是**深绿渐变**(#124C31 → #051811),不是纯黑。
        // 之前按一张偏暗的截图判断成纯黑,导致移植过来的星轨完全看不见。
        let background = Theme.androidBackground()
        background.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(background)
        NSLayoutConstraint.activate([
            background.topAnchor.constraint(equalTo: view.topAnchor),
            background.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            background.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            background.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func setupSearchBar() {
        searchBar.layer.cornerRadius = 24
        searchBar.layer.borderWidth = 0.7
        searchBar.layer.borderColor = UIColor(hex: 0x5ECFB5, alpha: 0.4).cgColor
        searchBar.clipsToBounds = true
        searchBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(searchBar)

        let icon = UIImageView(image: UIImage(systemName: "magnifyingglass"))
        icon.tintColor = .white
        icon.translatesAutoresizingMaskIntoConstraints = false
        searchBar.addSubview(icon)

        let placeholder = UILabel()
        placeholder.text = "搜索房间号/好友"
        placeholder.textColor = UIColor(white: 1, alpha: 0.85)
        placeholder.font = Theme.Font.body
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        searchBar.addSubview(placeholder)

        // 安卓搜索栏右端还有两个按钮:电视图标(快捷进直播)与关闭 X
        let tvButton = UIButton(type: .system)
        tvButton.setImage(UIImage(systemName: "tv"), for: .normal)
        tvButton.tintColor = Theme.Color.androidBgTop
        tvButton.backgroundColor = Theme.Color.androidAccent
        tvButton.layer.cornerRadius = 18
        tvButton.translatesAutoresizingMaskIntoConstraints = false
        tvButton.addTarget(self, action: #selector(tvTapped), for: .touchUpInside)
        searchBar.addSubview(tvButton)

        let closeButton = UIButton(type: .system)
        closeButton.setImage(UIImage(systemName: "xmark"), for: .normal)
        closeButton.tintColor = UIColor(white: 1, alpha: 0.7)
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        searchBar.addSubview(closeButton)

        NSLayoutConstraint.activate([
            // 圆形按钮压在搜索栏右边缘外(安卓就是这个位置)
            // 略微内缩,不能把按钮推出屏幕(之前 +6 被右边缘切掉一半)
            tvButton.trailingAnchor.constraint(equalTo: searchBar.trailingAnchor, constant: -4),
            tvButton.centerYAnchor.constraint(equalTo: searchBar.centerYAnchor),
            tvButton.widthAnchor.constraint(equalToConstant: 36),
            tvButton.heightAnchor.constraint(equalToConstant: 36),

            closeButton.trailingAnchor.constraint(equalTo: searchBar.trailingAnchor, constant: -42),
            closeButton.centerYAnchor.constraint(equalTo: searchBar.centerYAnchor),
            closeButton.widthAnchor.constraint(equalToConstant: 22),
            closeButton.heightAnchor.constraint(equalToConstant: 22)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(searchTapped))
        searchBar.addGestureRecognizer(tap)

        // 右上角品牌装饰(安卓 `ui_brand_mark` 是 35% 透明度的背景图,
        // 压在搜索栏/卡片下层,不是可交互按钮)。之前按不透明、置顶画,
        // 把搜索框和右上角开播按钮盖住了。
        let brand = UIImageView(image: UIImage(named: "ui_brand_mark"))
        brand.contentMode = .scaleAspectFit
        brand.alpha = 0.35
        brand.isUserInteractionEnabled = false
        brand.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(brand, belowSubview: searchBar)

        NSLayoutConstraint.activate([
            brand.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            brand.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 12),
            brand.widthAnchor.constraint(equalToConstant: 108),
            brand.heightAnchor.constraint(equalToConstant: 85),

            searchBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            searchBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            searchBar.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            searchBar.heightAnchor.constraint(equalToConstant: 44),

            icon.leadingAnchor.constraint(equalTo: searchBar.leadingAnchor, constant: 12),
            icon.centerYAnchor.constraint(equalTo: searchBar.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),

            placeholder.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 8),
            placeholder.centerYAnchor.constraint(equalTo: searchBar.centerYAnchor),
            placeholder.trailingAnchor.constraint(lessThanOrEqualTo: searchBar.trailingAnchor, constant: -64)
        ])
    }

    private func setupCategoryBar() {
        // 安卓分类条包在一个圆角深色容器里
        let categoryCard = UIView()
        categoryCard.backgroundColor = UIColor(white: 1, alpha: 0.05)
        categoryCard.layer.cornerRadius = 22
        categoryCard.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(categoryCard)
        self.categoryCard = categoryCard

        categoryScroll.showsHorizontalScrollIndicator = false
        categoryScroll.translatesAutoresizingMaskIntoConstraints = false
        categoryCard.addSubview(categoryScroll)

        categoryStack.axis = .horizontal
        categoryStack.spacing = 26
        categoryStack.alignment = .center
        categoryStack.translatesAutoresizingMaskIntoConstraints = false
        categoryScroll.addSubview(categoryStack)

        NSLayoutConstraint.activate([
            categoryCard.topAnchor.constraint(equalTo: searchBar.bottomAnchor, constant: 10),
            categoryCard.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            categoryCard.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
            categoryCard.heightAnchor.constraint(equalToConstant: 52),

            categoryScroll.topAnchor.constraint(equalTo: categoryCard.topAnchor),
            categoryScroll.leadingAnchor.constraint(equalTo: categoryCard.leadingAnchor, constant: 14),
            categoryScroll.trailingAnchor.constraint(equalTo: categoryCard.trailingAnchor, constant: -14),
            categoryScroll.bottomAnchor.constraint(equalTo: categoryCard.bottomAnchor),

            categoryStack.topAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.topAnchor),
            categoryStack.leadingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.leadingAnchor),
            categoryStack.trailingAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.trailingAnchor),
            categoryStack.bottomAnchor.constraint(equalTo: categoryScroll.contentLayoutGuide.bottomAnchor),
            categoryStack.heightAnchor.constraint(equalTo: categoryScroll.frameLayoutGuide.heightAnchor)
        ])

        // 「派对」下的房间类型(音频 / 小窝 / KTV)。非派对频道时收起为 0 高。
        roomTypeBar.axis = .horizontal
        roomTypeBar.spacing = 8
        roomTypeBar.alignment = .center
        roomTypeBar.translatesAutoresizingMaskIntoConstraints = false
        roomTypeBar.isHidden = true
        view.addSubview(roomTypeBar)
        let roomTypeHeight = roomTypeBar.heightAnchor.constraint(equalToConstant: 0)
        roomTypeHeight.isActive = true
        roomTypeBarHeight = roomTypeHeight
        NSLayoutConstraint.activate([
            roomTypeBar.topAnchor.constraint(equalTo: categoryCard.bottomAnchor),
            roomTypeBar.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            roomTypeBar.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -12)
        ])
        rebuildRoomTypeButtons()

        rebuildCategoryButtons()
    }

    private func rebuildCategoryButtons() {
        categoryStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, channel) in channels.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(channel.title, for: .normal)
            button.titleLabel?.font = index == selectedChannelIndex
                ? UIFont.systemFont(ofSize: 19, weight: .bold)
                : UIFont.systemFont(ofSize: 18, weight: .regular)
            button.setTitleColor(index == selectedChannelIndex
                                 ? Theme.Color.androidAccent
                                 : UIColor(white: 1, alpha: 0.75), for: .normal)
            button.tag = index
            button.addTarget(self, action: #selector(categoryTapped(_:)), for: .touchUpInside)
            categoryStack.addArrangedSubview(button)
        }
    }

    private var isPartyChannelSelected: Bool {
        guard channels.indices.contains(selectedChannelIndex) else { return false }
        if case .party = channels[selectedChannelIndex].filter { return true }
        return false
    }

    private func rebuildRoomTypeButtons() {
        roomTypeBar.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for (index, item) in partyRoomTypes.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(item.title, for: .normal)
            button.titleLabel?.font = Theme.Font.footnote
            let selected = item.id == selectedPartyRoomTypeId
            button.setTitleColor(selected ? Theme.Color.androidBgTop : .white, for: .normal)
            button.backgroundColor = selected
                ? Theme.Color.androidAccent
                : UIColor(white: 1, alpha: 0.08)
            button.layer.cornerRadius = 14
            button.tag = index
            button.addTarget(self, action: #selector(roomTypeTapped(_:)), for: .touchUpInside)
            roomTypeBar.addArrangedSubview(button)
        }
    }

    private func updateRoomTypeBarVisibility() {
        let show = isPartyChannelSelected
        roomTypeBar.isHidden = !show
        roomTypeBarHeight?.constant = show ? 34 : 0
    }

    private func setupBanner() {
        bannerView.backgroundColor = UIColor(white: 1, alpha: 0.05)
        bannerView.layer.cornerRadius = 12
        bannerView.clipsToBounds = true
        bannerView.contentMode = .scaleAspectFill
        bannerView.isHidden = true
        bannerView.isUserInteractionEnabled = true
        bannerView.translatesAutoresizingMaskIntoConstraints = false
        bannerView.addGestureRecognizer(UITapGestureRecognizer(target: self,
                                                               action: #selector(bannerTapped)))
        view.addSubview(bannerView)

        let height = bannerView.heightAnchor.constraint(equalToConstant: 0)
        height.isActive = true
        bannerHeight = height

        NSLayoutConstraint.activate([
            bannerView.topAnchor.constraint(equalTo: roomTypeBar.bottomAnchor, constant: 10),
            bannerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            bannerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12)
        ])

        Task {
            do {
                let list = try await HomeViewModel.fetchBanners()
                guard !list.isEmpty else { return }
                await MainActor.run {
                    self.banners = list
                    self.bannerIndex = 0
                    self.showBanner(at: 0)
                    self.bannerView.isHidden = false
                    self.bannerHeight?.constant = 90
                    self.startBannerTimer()
                }
            } catch {
                Log.warn("轮播图拉取失败: \(error.localizedDescription)")
            }
        }
    }

    private func startBannerTimer() {
        bannerTimer?.invalidate()
        guard banners.count > 1 else { return }
        bannerTimer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            guard let self, !self.banners.isEmpty else { return }
            let next = (self.bannerIndex + 1) % self.banners.count
            self.bannerIndex = next
            self.showBanner(at: next)
        }
    }

    private func showBanner(at index: Int) {
        guard banners.indices.contains(index) else { return }
        let item = banners[index]
        guard let urlString = bannerImageURLString(for: item),
              let url = URL(string: urlString) else { return }
        bannerView.setImage(url: url)
    }

    /// 轮播图地址。`type == 1` 是视频,取首帧截图当封面(对齐安卓 `BannerItemBean.imageUrl`)。
    private func bannerImageURLString(for item: [String: Any]) -> String? {
        guard let raw = (item["image"] as? String)
            ?? (item["imgUrl"] as? String)
            ?? (item["url"] as? String) else { return nil }
        let type = (item["type"] as? NSNumber)?.intValue
            ?? Int(item["type"] as? String ?? "") ?? 0
        if type == 1, !raw.contains("x-oss-process") {
            return raw + "?x-oss-process=video/snapshot,t_0,m_fast"
        }
        return raw
    }

    private func intValue(_ value: Any?) -> Int {
        if let number = value as? NSNumber { return number.intValue }
        if let string = value as? String { return Int(string) ?? 0 }
        return 0
    }

    deinit {
        bannerTimer?.invalidate()
    }

    /// 轮播点击,对齐安卓 `HomeListAdapter`:
    /// - skipType 2 → `content` 是网页地址
    /// - skipType 3 → `business` 是网页地址
    /// - 其余 → 看大图
    @objc private func bannerTapped() {
        guard banners.indices.contains(bannerIndex) else { return }
        let item = banners[bannerIndex]
        let skipType = intValue(item["skipType"])
        let webURLString: String?
        switch skipType {
        case 2:
            webURLString = item["content"] as? String
        case 3:
            webURLString = item["business"] as? String
        default:
            webURLString = nil
        }
        if let webURLString, let url = URL(string: webURLString), url.scheme != nil {
            let controller = WebPageViewController(url: url)
            controller.hidesBottomBarWhenPushed = true
            navigationController?.pushViewController(controller, animated: true)
            return
        }
        guard let urlString = bannerImageURLString(for: item) else { return }
        let browser = PhotoBrowserViewController(images: [urlString], startIndex: 0)
        browser.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(browser, animated: true)
    }

    private func setupGrid() {
        // 注意:UICollectionViewFlowLayout 没有 delegate 属性,
        // 尺寸由 collectionView 的 delegate(onstraints 里的 UICollectionViewDelegateFlowLayout)提供。
        collectionView = UICollectionView(frame: .zero, collectionViewLayout: gridLayout)
        collectionView.backgroundColor = .clear
        collectionView.showsVerticalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(RoomCardCell.self, forCellWithReuseIdentifier: RoomCardCell.reuseID)
        collectionView.refreshControl = refreshControl
        collectionView.contentInset.bottom = 12
        refreshControl.tintColor = Theme.Color.androidAccent
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        collectionView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(collectionView)

        emptyLabel.text = "当前分类还没有直播"
        emptyLabel.font = Theme.Font.body
        emptyLabel.textColor = UIColor(white: 1, alpha: 0.6)
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: bannerView.bottomAnchor, constant: 10),
            collectionView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func bind() {
        viewModel.onChange = { [weak self] state in
            guard let self else { return }
            switch state {
            case .idle:
                break
            case .loading:
                self.emptyLabel.isHidden = true
            case .loaded:
                self.collectionView.reloadData()
                self.updateEmptyState()
            case let .failed(message):
                self.showToast(message)
                self.updateEmptyState()
            }
            self.refreshControl.endRefreshing()
        }
    }

    private func updateEmptyState() {
        emptyLabel.isHidden = !visibleRooms.isEmpty
    }

    /// 当前频道的房间。筛选已交给后端参数(`status / type / directTypeId / directTagsId`),
    /// 不再按 `tagName` 在前端二次过滤。
    private var visibleRooms: [RoomSummary] {
        viewModel.rooms
    }

    // MARK: - Actions

    @objc private func categoryTapped(_ sender: UIButton) {
        guard channels.indices.contains(sender.tag), sender.tag != selectedChannelIndex else { return }
        let channel = channels[sender.tag]
        if channel.filter == .follow, !AuthManager.shared.isLoggedIn {
            showToast("请先登录")
            return
        }
        selectedChannelIndex = sender.tag
        rebuildCategoryButtons()
        updateRoomTypeBarVisibility()
        collectionView.reloadData()
        updateEmptyState()
        switch channel.filter {
        case .party:
            // 派对频道进入时用当前选中的房间类型(默认音频)
            Task { await viewModel.reload(filter: .party(roomTypeId: selectedPartyRoomTypeId)) }
        default:
            Task { await viewModel.reload(filter: channel.filter) }
        }
    }

    @objc private func roomTypeTapped(_ sender: UIButton) {
        guard partyRoomTypes.indices.contains(sender.tag) else { return }
        let id = partyRoomTypes[sender.tag].id
        guard id != selectedPartyRoomTypeId else { return }
        selectedPartyRoomTypeId = id
        rebuildRoomTypeButtons()
        Task { await viewModel.reload(filter: .party(roomTypeId: id)) }
    }

    @objc private func tvTapped() {
        // 安卓这里是开播入口(右上角电视图标)
        let setup = BroadcastSetupViewController()
        setup.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(setup, animated: true)
    }

    @objc private func closeTapped() {
        searchBar.isHidden = true
    }

    @objc private func searchTapped() {
        let controller = SearchViewController()
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func pullToRefresh() {
        Task { await viewModel.reload() }
    }
}

// MARK: - 网格布局

extension HomeViewController: UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        let inset: CGFloat = 12
        let spacing: CGFloat = 8
        let usable = collectionView.bounds.width - inset * 2 - spacing
        let width = floor(usable / 2)
        // 安卓卡片高宽比约 1.12
        return CGSize(width: width, height: floor(width * 1.12))
    }
}

// MARK: - 数据源

extension HomeViewController: UICollectionViewDataSource {

    func collectionView(_ collectionView: UICollectionView,
                        numberOfItemsInSection section: Int) -> Int {
        visibleRooms.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: RoomCardCell.reuseID, for: indexPath) as? RoomCardCell else {
            return UICollectionViewCell()
        }
        cell.configure(with: visibleRooms[indexPath.item])
        return cell
    }
}

// MARK: - 点击

extension HomeViewController: UICollectionViewDelegate {

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)
        let room = visibleRooms[indexPath.item]
        let controller = RoomViewController(roomId: room.id, anchorUserId: room.anchorId)
        controller.hidesBottomBarWhenPushed = true
        navigationController?.pushViewController(controller, animated: true)
    }
}
