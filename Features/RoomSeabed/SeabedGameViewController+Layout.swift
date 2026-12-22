import UIKit

extension SeabedGameViewController {

    // MARK: - 布局

    func setupUI() {
        view.backgroundColor = Theme.Color.background

        noticeContainer.backgroundColor = Theme.Color.surface
        noticeContainer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(noticeContainer)

        noticeLabel.text = "公告：暂无中奖公告"
        noticeLabel.font = Theme.Font.caption
        noticeLabel.textColor = Theme.Color.gold
        noticeLabel.numberOfLines = 1
        noticeLabel.lineBreakMode = .byTruncatingTail
        noticeLabel.translatesAutoresizingMaskIntoConstraints = false
        noticeContainer.addSubview(noticeLabel)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.contentInsetAdjustmentBehavior = .never
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 12
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        let bottomBar = UIView()
        bottomBar.backgroundColor = Theme.Color.surface
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)

        let bottomStack = UIStackView()
        bottomStack.axis = .vertical
        bottomStack.spacing = 8
        bottomStack.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(bottomStack)

        NSLayoutConstraint.activate([
            noticeContainer.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            noticeContainer.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            noticeContainer.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            noticeContainer.heightAnchor.constraint(equalToConstant: 34),

            noticeLabel.leadingAnchor.constraint(equalTo: noticeContainer.leadingAnchor, constant: 16),
            noticeLabel.trailingAnchor.constraint(equalTo: noticeContainer.trailingAnchor, constant: -16),
            noticeLabel.centerYAnchor.constraint(equalTo: noticeContainer.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: noticeContainer.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: bottomBar.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 12),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor,
                                                  constant: Theme.Metric.horizontalInset),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor,
                                                   constant: -Theme.Metric.horizontalInset),

            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            bottomStack.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: 10),
            bottomStack.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 16),
            bottomStack.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor, constant: -16),
            bottomStack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])

        // 余额 / 倒计时
        balanceLabel.text = "海洋露珠：--"
        balanceLabel.font = Theme.Font.title
        balanceLabel.textColor = Theme.Color.textPrimary

        countdownLabel.text = "加载中…"
        countdownLabel.font = Theme.Font.number
        countdownLabel.textColor = Theme.Color.gold
        countdownLabel.textAlignment = .right
        countdownLabel.setContentHuggingPriority(.required, for: .horizontal)
        countdownLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let headerRow = UIStackView(arrangedSubviews: [balanceLabel, countdownLabel])
        headerRow.axis = .horizontal
        headerRow.alignment = .center
        headerRow.spacing = 8
        contentStack.addArrangedSubview(headerRow)

        roundHintLabel.text = "正在同步轮次…"
        roundHintLabel.font = Theme.Font.footnote
        roundHintLabel.textColor = Theme.Color.textSecondary
        roundHintLabel.numberOfLines = 0
        contentStack.addArrangedSubview(roundHintLabel)

        // 快捷入口
        let quickRow = UIStackView(arrangedSubviews: [
            makeQuickButton(title: "规则", action: #selector(ruleTapped)),
            makeQuickButton(title: "兑换露珠", action: #selector(exchangeTapped)),
            makeQuickButton(title: "消费记录", action: #selector(consumeRecordsTapped)),
            makeQuickButton(title: "探险记录", action: #selector(exploreRecordsTapped))
        ])
        quickRow.axis = .horizontal
        quickRow.alignment = .center
        quickRow.distribution = .fillEqually
        quickRow.spacing = 8
        contentStack.addArrangedSubview(quickRow)

        let sectionTitle = UILabel()
        sectionTitle.text = "海洋生物"
        sectionTitle.font = Theme.Font.caption
        sectionTitle.textColor = Theme.Color.textTertiary
        contentStack.addArrangedSubview(sectionTitle)

        speciesStack.axis = .vertical
        speciesStack.alignment = .fill
        speciesStack.spacing = 8
        contentStack.addArrangedSubview(speciesStack)

        // 底部操作区
        let stepTitleLabel = UILabel()
        stepTitleLabel.text = "每次数量"
        stepTitleLabel.font = Theme.Font.footnote
        stepTitleLabel.textColor = Theme.Color.textSecondary
        stepTitleLabel.setContentHuggingPriority(.required, for: .horizontal)

        stepControl.selectedSegmentIndex = 0
        stepControl.backgroundColor = Theme.Color.surfaceElevated
        stepControl.selectedSegmentTintColor = Theme.Color.surface
        stepControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        stepControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary], for: .selected)
        stepControl.addTarget(self, action: #selector(stepChanged), for: .valueChanged)

        let stepRow = UIStackView(arrangedSubviews: [stepTitleLabel, stepControl])
        stepRow.axis = .horizontal
        stepRow.alignment = .center
        stepRow.spacing = 10
        bottomStack.addArrangedSubview(stepRow)

        totalLabel.text = "本次合计：0 露珠"
        totalLabel.font = Theme.Font.footnote
        totalLabel.textColor = Theme.Color.gold
        bottomStack.addArrangedSubview(totalLabel)

        submitButton.setTitle("确认下注", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.bodyMedium
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.setTitleColor(Theme.Color.textTertiary, for: .disabled)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = Theme.Metric.cornerMedium
        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        submitButton.heightAnchor.constraint(equalToConstant: 46).isActive = true
        bottomStack.addArrangedSubview(submitButton)

        updateBalanceLabel()
        updateRoundUI()
        updateSubmitUI()
    }

    private func makeQuickButton(title: String, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.caption
        button.setTitleColor(Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = Theme.Color.surfaceElevated
        button.layer.cornerRadius = Theme.Metric.cornerSmall
        button.addTarget(self, action: action, for: .touchUpInside)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.8
        return button
    }

    func configureLoginRequired() {
        countdownLabel.text = "请先登录"
        roundHintLabel.text = "登录后重新进入即可参与海底探险。"
        submitButton.isEnabled = false
        submitButton.backgroundColor = Theme.Color.surfaceElevated
        submitButton.setTitleColor(Theme.Color.textTertiary, for: .normal)
        noticeLabel.text = "公告：请先登录后再查看"
    }
}
