import UIKit

/// 银行卡列表。对应安卓 `BankCardListActivity`(现代多银行卡版本)。
final class BankCardListViewController: BaseViewController {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let emptyLabel = UILabel()
    private var cards: [BankCard] = []
    private var isLoading = false

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "银行卡"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add, target: self, action: #selector(addTapped)
        )
        setupUI()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 84
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(BankCardCell.self, forCellReuseIdentifier: BankCardCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center
        emptyLabel.numberOfLines = 0
        emptyLabel.text = "还没有银行卡"
        emptyLabel.isHidden = true
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            emptyLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
    }

    @objc private func addTapped() {
        navigationController?.pushViewController(BankCardFormViewController(), animated: true)
    }

    @objc private func pullToRefresh() {
        load()
    }

    private func load() {
        guard AuthManager.shared.isLoggedIn else {
            refreshControl.endRefreshing()
            return
        }
        guard !isLoading else {
            refreshControl.endRefreshing()
            return
        }
        isLoading = true
        Task {
            do {
                let cards = try await WithdrawService.loadBankCards()
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.cards = cards
                    self.tableView.reloadData()
                    self.emptyLabel.isHidden = !cards.isEmpty
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                }
            }
        }
    }

    private func confirmDelete(_ card: BankCard) {
        let alert = UIAlertController(title: "解绑银行卡",
                                      message: "确定解绑 \(card.displayTitle)？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "解绑", style: .destructive) { [weak self] _ in
            self?.delete(card)
        })
        present(alert, animated: true)
    }

    private func delete(_ card: BankCard) {
        showLoading("解绑中")
        Task {
            do {
                try await WithdrawService.deleteBankCard(id: card.id)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("已解绑")
                    self.load()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

extension BankCardListViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        cards.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: BankCardCell.reuseID,
                                                for: indexPath)
        if let cell = cell as? BankCardCell, cards.indices.contains(indexPath.row) {
            cell.configure(with: cards[indexPath.row])
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard cards.indices.contains(indexPath.row) else { return }
        let form = BankCardFormViewController(card: cards[indexPath.row])
        navigationController?.pushViewController(form, animated: true)
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
    -> UISwipeActionsConfiguration? {
        guard cards.indices.contains(indexPath.row) else { return nil }
        let card = cards[indexPath.row]
        let action = UIContextualAction(style: .destructive, title: "解绑") { [weak self] _, _, completion in
            self?.confirmDelete(card)
            completion(true)
        }
        action.backgroundColor = Theme.Color.brand
        return UISwipeActionsConfiguration(actions: [action])
    }
}

private final class BankCardCell: UITableViewCell {

    static let reuseID = "BankCardCell"

    private let card = UIView()
    private let bankNameLabel = UILabel()
    private let numberLabel = UILabel()
    private let holderLabel = UILabel()

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        setup()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setup() {
        backgroundColor = .clear
        selectionStyle = .none

        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerMedium
        card.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(card)

        bankNameLabel.font = Theme.Font.bodyMedium
        bankNameLabel.textColor = Theme.Color.textPrimary
        bankNameLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(bankNameLabel)

        numberLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 15, weight: .medium)
        numberLabel.textColor = Theme.Color.textSecondary
        numberLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(numberLabel)

        holderLabel.font = Theme.Font.caption
        holderLabel.textColor = Theme.Color.textTertiary
        holderLabel.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(holderLabel)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 4),
            card.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 12),
            card.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -12),
            card.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -4),

            bankNameLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 12),
            bankNameLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            bankNameLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),

            numberLabel.topAnchor.constraint(equalTo: bankNameLabel.bottomAnchor, constant: 5),
            numberLabel.leadingAnchor.constraint(equalTo: bankNameLabel.leadingAnchor),
            numberLabel.trailingAnchor.constraint(equalTo: bankNameLabel.trailingAnchor),

            holderLabel.topAnchor.constraint(equalTo: numberLabel.bottomAnchor, constant: 4),
            holderLabel.leadingAnchor.constraint(equalTo: bankNameLabel.leadingAnchor),
            holderLabel.trailingAnchor.constraint(equalTo: bankNameLabel.trailingAnchor)
        ])
    }

    func configure(with card: BankCard) {
        bankNameLabel.text = card.cardBankName.isEmpty ? "银行卡" : card.cardBankName
        numberLabel.text = card.maskedNumber
        holderLabel.text = [card.cardRealName, card.cardBankOpening]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }
}
