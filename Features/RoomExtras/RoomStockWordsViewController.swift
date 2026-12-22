import UIKit

/// 房间常用语。
///
/// 安卓 `LiveVideoPresenter.getStockList / addStock / updateStock / deleteStock`
/// 对应的四个接口。列表属于当前登录用户，不属于某个房间；点击一句即发送到
/// 当前房间公屏。`onSendWord` 由 `RoomExtrasMenuViewController` 注入，发送后
/// 关闭整个「房间更多」弹层。
final class RoomStockWordsViewController: BaseViewController {

    var onSendWord: ((String) -> Void)?

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()

    private var words: [RoomStockWord] = []
    private var isLoading = false
    private var isMutating = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "常用语"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            barButtonSystemItem: .add,
            target: self,
            action: #selector(addTapped)
        )
        setupUI()
        load()
    }

    private func setupUI() {
        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 56
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "stock")
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        emptyLabel.text = "还没有常用语，点右上角添加"
        emptyLabel.font = Theme.Font.footnote
        emptyLabel.textColor = Theme.Color.textTertiary
        emptyLabel.textAlignment = .center

        NSLayoutConstraint.activate([
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    private func load() {
        guard !isLoading else { return }
        isLoading = true
        showLoading("加载常用语")
        Task {
            do {
                let items = try await RoomStockWordService.fetch()
                await MainActor.run {
                    self.isLoading = false
                    self.words = items
                    self.hideLoading()
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func render() {
        tableView.reloadData()
        emptyLabel.isHidden = !words.isEmpty
        if words.isEmpty {
            tableView.backgroundView = emptyLabel
        } else {
            tableView.backgroundView = nil
        }
    }

    @objc private func addTapped() {
        guard !isMutating else { return }
        presentEditor(title: "添加常用语") { [weak self] word in
            self?.add(word: word)
        }
    }

    private func presentEditor(title: String,
                               existingWord: String? = nil,
                               onSave: @escaping (String) -> Void) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        alert.addTextField { field in
            field.text = existingWord
            field.placeholder = "输入常用语"
            field.clearButtonMode = .whileEditing
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "保存", style: .default) { [weak alert] _ in
            let input = alert?.textFields?.first?.text ?? ""
            guard let word = RoomStockWordValidator.normalized(input) else {
                self.showToast("常用语不能为空")
                return
            }
            onSave(word)
        })
        present(alert, animated: true)
    }

    private func add(word: String) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("保存中")
        Task {
            do {
                try await RoomStockWordService.add(word: word)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已添加")
                    self.load()
                }
            } catch {
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func edit(_ item: RoomStockWord) {
        guard !isMutating else { return }
        presentEditor(title: "编辑常用语", existingWord: item.word) { [weak self] word in
            self?.update(item, word: word)
        }
    }

    private func update(_ item: RoomStockWord, word: String) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("保存中")
        Task {
            do {
                try await RoomStockWordService.update(stockId: item.id, word: word)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showToast("已保存")
                    self.load()
                }
            } catch {
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func confirmDelete(_ item: RoomStockWord) {
        guard !isMutating else { return }
        let alert = UIAlertController(title: "删除常用语",
                                      message: "确定删除「\(item.word)」？",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
            self?.delete(item)
        })
        present(alert, animated: true)
    }

    private func delete(_ item: RoomStockWord) {
        guard !isMutating else { return }
        isMutating = true
        showLoading("删除中")
        Task {
            do {
                try await RoomStockWordService.delete(stockId: item.id)
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.words.removeAll { $0.id == item.id }
                    self.render()
                    self.showToast("已删除")
                }
            } catch {
                await MainActor.run {
                    self.isMutating = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

extension RoomStockWordsViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        words.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "stock", for: indexPath)
        guard words.indices.contains(indexPath.row) else { return cell }
        var content = cell.defaultContentConfiguration()
        content.text = words[indexPath.row].word
        content.textProperties.font = Theme.Font.body
        content.textProperties.color = Theme.Color.textPrimary
        content.textProperties.numberOfLines = 0
        content.secondaryText = "点击发送"
        content.secondaryTextProperties.font = Theme.Font.caption
        content.secondaryTextProperties.color = Theme.Color.textTertiary
        cell.contentConfiguration = content
        cell.backgroundColor = .clear
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard words.indices.contains(indexPath.row) else { return }
        onSendWord?(words[indexPath.row].word)
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard words.indices.contains(indexPath.row) else { return nil }
        let item = words[indexPath.row]

        let deleteAction = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            self?.confirmDelete(item)
            completion(true)
        }
        let editAction = UIContextualAction(style: .normal, title: "编辑") { [weak self] _, _, completion in
            self?.edit(item)
            completion(true)
        }
        editAction.backgroundColor = Theme.Color.surfaceElevated
        return UISwipeActionsConfiguration(actions: [deleteAction, editAction])
    }
}
