import UIKit

/// 发起竞拍（拍拍）表单。
///
/// 对应 Android `AddAuctionPop`，接口 `direct/directPatApply/initiatePat`。
/// 需要：拍拍关系（`userRelation/relationList?type=2`）、生效时长
/// （`directPatDuration/list`）、一口价礼物（`goods/goods/giftList?giftType=1`）。
/// 房间需要先通过「更换房型 / 转 KTV」里的「转拍卖房」开启拍拍，否则后端会返回
/// 「房间未开启拍拍」。
final class RoomAuctionCreateViewController: BaseViewController {

    private let roomId: String

    private var relations: [RoomRelationOption] = []
    private var durations: [RoomAuctionDuration] = []
    private var gifts: [RoomAuctionGift] = []

    private var selectedRelation: RoomRelationOption?
    private var selectedDuration: RoomAuctionDuration?
    private var selectedGift: RoomAuctionGift?
    private var isSubmitting = false

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let relationButton = UIButton(type: .system)
    private let durationButton = UIButton(type: .system)
    private let giftButton = UIButton(type: .system)
    private let auctionDurationField = UITextField()
    private let giftNumField = UITextField()
    private let submitButton = UIButton(type: .system)
    private let notice = RoomExtrasNoticeView()

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "发起竞拍"
        setupUI()

        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再发起竞拍", retryTitle: nil)
            submitButton.isEnabled = false
            return
        }
        load(showSpinner: true)
    }

    // MARK: - UI

    private func setupUI() {
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        contentStack.addArrangedSubview(makeLabel("拍拍关系"))
        configureSelectButton(relationButton, title: "选择拍拍关系")
        relationButton.addTarget(self, action: #selector(relationTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(relationButton)

        contentStack.addArrangedSubview(makeLabel("生效时长"))
        configureSelectButton(durationButton, title: "选择生效时长")
        durationButton.addTarget(self, action: #selector(durationTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(durationButton)

        contentStack.addArrangedSubview(makeLabel("竞拍礼物（一口价）"))
        configureSelectButton(giftButton, title: "选择竞拍礼物")
        giftButton.addTarget(self, action: #selector(giftTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(giftButton)

        contentStack.addArrangedSubview(makeLabel("竞拍时长（分钟）"))
        configureTextField(auctionDurationField, placeholder: "1 - 99")
        auctionDurationField.keyboardType = .numberPad
        contentStack.addArrangedSubview(auctionDurationField)

        contentStack.addArrangedSubview(makeLabel("一口价礼物数量"))
        configureTextField(giftNumField, placeholder: "默认 1")
        giftNumField.keyboardType = .numberPad
        giftNumField.text = "1"
        contentStack.addArrangedSubview(giftNumField)

        let hint = UILabel()
        hint.text = "发起后需要房主或管理员在竞拍页点击开始；观众可在「竞拍申请」与「竞拍排行」中参与。"
        hint.font = Theme.Font.caption
        hint.textColor = Theme.Color.textTertiary
        hint.numberOfLines = 0
        contentStack.addArrangedSubview(hint)

        submitButton.setTitle("发起竞拍", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.bodyMedium
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = 20
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        contentStack.addArrangedSubview(submitButton)

        notice.translatesAutoresizingMaskIntoConstraints = false
        notice.isHidden = true
        notice.onRetry = { [weak self] in self?.load(showSpinner: true) }
        view.addSubview(notice)

        NSLayoutConstraint.activate([
            notice.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            notice.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    private func makeLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textSecondary
        return label
    }

    private func configureSelectButton(_ button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.body
        button.setTitleColor(Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = 12
        button.contentHorizontalAlignment = .leading
        button.contentEdgeInsets = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    private func configureTextField(_ field: UITextField, placeholder: String) {
        field.placeholder = placeholder
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = 12
        field.borderStyle = .none
        field.keyboardAppearance = .dark
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 16, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
    }

    // MARK: - 加载

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else { return }
        if showSpinner { showLoading("加载竞拍配置") }
        Task {
            do {
                let relationItems = try await RoomExtrasService.fetchAuctionRelations()
                let durationItems = try await RoomExtrasService.fetchAuctionDurations()
                let giftItems = try await RoomExtrasService.fetchAuctionGifts()
                await MainActor.run {
                    self.hideLoading()
                    self.relations = relationItems
                    self.durations = durationItems
                    self.gifts = giftItems
                    self.notice.hide()
                    self.updateButtons()
                    if relationItems.isEmpty {
                        self.showToast("还没有拍拍关系，可点击「选择关系」新建")
                    }
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                    let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    self.notice.show("加载配置失败：\(message)")
                }
            }
        }
    }

    private func reloadRelations() {
        Task {
            do {
                let items = try await RoomExtrasService.fetchAuctionRelations()
                await MainActor.run {
                    self.relations = items
                    self.updateButtons()
                }
            } catch {
                await MainActor.run { self.showError(error) }
            }
        }
    }

    private func updateButtons() {
        relationButton.setTitle(selectedRelation?.name ?? "选择拍拍关系", for: .normal)
        durationButton.setTitle(selectedDuration?.title ?? "选择生效时长", for: .normal)
        if let gift = selectedGift {
            giftButton.setTitle("\(gift.name)（\(gift.priceText)）", for: .normal)
        } else {
            giftButton.setTitle("选择竞拍礼物", for: .normal)
        }
    }

    // MARK: - 选择

    @objc private func relationTapped() {
        let sheet = UIAlertController(title: "选择拍拍关系", message: nil, preferredStyle: .actionSheet)
        for relation in relations where !relation.id.isEmpty {
            sheet.addAction(UIAlertAction(title: relation.name, style: .default) { [weak self] _ in
                self?.selectedRelation = relation
                self?.updateButtons()
            })
        }
        sheet.addAction(UIAlertAction(title: "新建自定义关系", style: .default) { [weak self] _ in
            self?.promptNewRelation()
        })
        sheet.addAction(UIAlertAction(title: "删除自定义关系", style: .destructive) { [weak self] _ in
            self?.promptDeleteRelation()
        })
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        configurePopover(for: sheet)
        present(sheet, animated: true)
    }

    @objc private func durationTapped() {
        let sheet = UIAlertController(title: "选择生效时长", message: nil, preferredStyle: .actionSheet)
        for duration in durations {
            sheet.addAction(UIAlertAction(title: duration.title, style: .default) { [weak self] _ in
                self?.selectedDuration = duration
                self?.updateButtons()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        configurePopover(for: sheet)
        present(sheet, animated: true)
    }

    @objc private func giftTapped() {
        let sheet = UIAlertController(title: "选择竞拍礼物", message: nil, preferredStyle: .actionSheet)
        for gift in gifts {
            let title = "\(gift.name)（\(gift.priceText)）"
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.selectedGift = gift
                self?.updateButtons()
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        configurePopover(for: sheet)
        present(sheet, animated: true)
    }

    private func configurePopover(for sheet: UIAlertController) {
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = view
            popover.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
    }

    private func promptNewRelation() {
        let alert = UIAlertController(title: "新建拍拍关系", message: "给关系起个名字", preferredStyle: .alert)
        alert.addTextField { field in
            field.placeholder = "例如：专属守护"
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "创建", style: .default) { [weak self, weak alert] _ in
            let name = alert?.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !name.isEmpty else {
                self?.showToast("请输入关系名称")
                return
            }
            guard let self else { return }
            self.showLoading("保存关系")
            Task {
                do {
                    try await RoomExtrasService.saveAuctionRelation(name: name)
                    await MainActor.run {
                        self.hideLoading()
                        self.showToast("关系已创建")
                        self.reloadRelations()
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    private func promptDeleteRelation() {
        let relations = relations.filter { !$0.id.isEmpty }
        guard !relations.isEmpty else {
            showToast("暂无可删除的关系")
            return
        }
        let sheet = UIAlertController(title: "删除自定义关系", message: nil, preferredStyle: .actionSheet)
        for relation in relations {
            sheet.addAction(UIAlertAction(title: relation.name, style: .destructive) { [weak self] _ in
                self?.confirmDeleteRelation(relation)
            })
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel))
        configurePopover(for: sheet)
        present(sheet, animated: true)
    }

    private func confirmDeleteRelation(_ relation: RoomRelationOption) {
        let alert = UIAlertController(title: "删除关系",
                                      message: "确定删除「\(relation.name)」吗？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            guard let self else { return }
            self.showLoading("删除中")
            Task {
                do {
                    try await UserExtendService.removeRelation(relationId: relation.id)
                    await MainActor.run {
                        self.hideLoading()
                        if self.selectedRelation?.id == relation.id {
                            self.selectedRelation = nil
                            self.updateButtons()
                        }
                        self.showToast("关系已删除")
                        self.reloadRelations()
                    }
                } catch {
                    await MainActor.run {
                        self.hideLoading()
                        self.showError(error)
                    }
                }
            }
        })
        present(alert, animated: true)
    }

    // MARK: - 提交

    @objc private func submitTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        guard !isSubmitting else { return }
        guard let relation = selectedRelation, !relation.id.isEmpty else {
            showToast("请选择拍拍关系")
            return
        }
        guard let duration = selectedDuration else {
            showToast("请选择生效时长")
            return
        }
        guard let gift = selectedGift, !gift.id.isEmpty else {
            showToast("请选择竞拍礼物")
            return
        }
        let durationText = auctionDurationField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let auctionDuration = Int(durationText), (1...99).contains(auctionDuration) else {
            showToast("竞拍时长请输入 1-99 分钟")
            return
        }
        let giftNumText = giftNumField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard let giftNum = Int(giftNumText), giftNum >= 1 else {
            showToast("礼物数量请输入大于 0 的整数")
            return
        }

        isSubmitting = true
        submitButton.isEnabled = false
        showLoading("发起竞拍")
        Task {
            do {
                try await RoomExtrasService.initiateAuction(roomId: roomId,
                                                            relationId: relation.id,
                                                            dayNum: duration.minuteNum,
                                                            auctionDuration: auctionDuration,
                                                            giftId: gift.id,
                                                            giftNum: giftNum)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("发起成功")
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.submitButton.isEnabled = true
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}
