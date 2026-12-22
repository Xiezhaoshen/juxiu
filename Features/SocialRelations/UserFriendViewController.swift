import UIKit

/// 子面板需要可手动刷新的能力(切 tab / 举报/申请后回到本页时重新拉取)。
protocol SocialReloadable: AnyObject {
    func reloadData()
}

/// 挚友 / 拍拍关系。
///
/// 对应 Android:
/// - `UserFriendFragment`(两个 Tab:挚友关系 / 拍拍关系)
/// - `UserFriendChildFragment`(挚友关系:bestFriendBy)
/// - `UserFriendPatFragment`(拍拍关系:patListBy + handListBy)
///
/// 自己的关系页右上角有「申请」入口,对应 `UserFriendFragment` 里
/// `tvAppleFriend` 仅在查看自己时显示。
final class UserFriendViewController: BaseViewController {

    private let userId: String

    private let segmented = UISegmentedControl(items: ["挚友关系", "拍拍关系"])
    private let container = UIView()

    private var currentChild: UIViewController?
    private var bestChild: BestFriendPanelViewController?
    private var patChild: PatRelationPanelViewController?
    private var hasAppeared = false

    private var currentUserId: String {
        AuthManager.shared.currentUser?.id ?? ""
    }

    private var isSelf: Bool {
        !currentUserId.isEmpty && currentUserId == userId
    }

    init(userId: String) {
        self.userId = userId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "挚友关系"

        if isSelf {
            navigationItem.rightBarButtonItem = UIBarButtonItem(
                title: "申请",
                style: .plain,
                target: self,
                action: #selector(applyTapped)
            )
        }

        setupUI()
        showBestFriend()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if hasAppeared {
            (currentChild as? SocialReloadable)?.reloadData()
        }
        hasAppeared = true
    }

    private func setupUI() {
        segmented.selectedSegmentIndex = 0
        segmented.selectedSegmentTintColor = Theme.Color.brand
        segmented.backgroundColor = Theme.Color.surface
        segmented.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        segmented.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        segmented.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmented.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmented)

        container.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(container)

        NSLayoutConstraint.activate([
            segmented.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 12),
            segmented.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            segmented.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            segmented.heightAnchor.constraint(equalToConstant: 34),

            container.topAnchor.constraint(equalTo: segmented.bottomAnchor, constant: 8),
            container.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            container.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            container.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])
    }

    private func showBestFriend() {
        if bestChild == nil {
            bestChild = BestFriendPanelViewController(userId: userId)
        }
        guard let child = bestChild else { return }
        show(child)
    }

    private func showPat() {
        if patChild == nil {
            patChild = PatRelationPanelViewController(userId: userId)
        }
        guard let child = patChild else { return }
        show(child)
    }

    private func show(_ child: UIViewController) {
        let wasLoaded = child.isViewLoaded
        if let currentChild, currentChild !== child {
            currentChild.willMove(toParent: nil)
            currentChild.view.removeFromSuperview()
            currentChild.removeFromParent()
        }

        addChild(child)
        child.view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(child.view)
        NSLayoutConstraint.activate([
            child.view.topAnchor.constraint(equalTo: container.topAnchor),
            child.view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            child.view.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])
        child.didMove(toParent: self)
        currentChild = child

        if wasLoaded {
            (child as? SocialReloadable)?.reloadData()
        }
    }

    @objc private func segmentChanged() {
        if segmented.selectedSegmentIndex == 0 {
            showBestFriend()
        } else {
            showPat()
        }
    }

    @objc private func applyTapped() {
        navigationController?.pushViewController(FriendApplyViewController(), animated: true)
    }
}
