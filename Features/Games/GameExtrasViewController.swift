import UIKit

/// 扩展游戏入口(小猫钓鱼 / 杀鬼子 / 挖矿 / 捞月湖 / 狼人杀身份)。
///
/// 这些接口在安卓端只有常量、没有页面引用；这里提供可操作的调试/补全页面，
/// 方便真机确认接口是否可用。
final class GameExtrasViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let stack = UIStackView()
    private var isBusy = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "游戏扩展"
        setupUI()
        buildButtons()
    }

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])
    }

    private func buildButtons() {
        addSection("小猫钓鱼")
        add("我的小鱼数量") { _ in
            let num = try await GameExtrasService.fetchFishNum()
            return "当前小鱼：\(num)"
        }
        add("小鱼商店") { [weak self] in
            let items = try await GameExtrasService.fetchFishStore()
            return items.prefix(10).map { item in
                "\(item.string("goodsName", "name") ?? "商品")  \(item.string("fishNum") ?? "0") 小鱼  id=\(item.string("id") ?? "")"
            }.joined(separator: "\n").ifEmpty("暂无商品")
        }
        add("我的押注记录") { _ in
            let items = try await GameExtrasService.fetchMyFishBets()
            return items.prefix(10).map { item in
                "id=\(item.string("id") ?? "") 押注=\(item.string("pointNum") ?? "") type=\(item.string("type") ?? "") 已提取=\(item.string("isExtract") ?? "")"
            }.joined(separator: "\n").ifEmpty("暂无记录")
        }
        add("添加押注") { [weak self] in
            self?.prompt(title: "添加押注", placeholders: ["pointNum", "type"]) { values in
                guard let point = Int(values[0]), let type = Int(values[1]) else { return }
                self?.action("已添加押注") {
                    try await GameExtrasService.addFishBet(pointNum: point, type: type)
                    return nil
                }
            }
            return nil
        }
        add("押注抓鱼") { [weak self] in
            self?.prompt(title: "押注抓鱼", placeholders: ["pointNum", "type"]) { values in
                guard let point = Int(values[0]), let type = Int(values[1]) else { return }
                self?.action("押注完成") {
                    try await GameExtrasService.coinsBet(pointNum: point, type: type)
                    return nil
                }
            }
            return nil
        }
        add("修改押注") { [weak self] in
            self?.prompt(title: "修改押注", placeholders: ["记录 id", "pointNum", "type"]) { values in
                guard let point = Int(values[1]), let type = Int(values[2]) else { return }
                self?.action("已修改押注") {
                    try await GameExtrasService.updateFishBet(id: values[0], pointNum: point, type: type)
                    return nil
                }
            }
            return nil
        }
        add("兑换小鱼商品") { [weak self] in
            self?.prompt(title: "兑换商品", placeholders: ["storeId", "goodsNum"]) { values in
                guard let num = Int(values[1]) else { return }
                self?.action("兑换成功") {
                    try await GameExtrasService.exchangeFishGoods(storeId: values[0], goodsNum: num)
                    return nil
                }
            }
            return nil
        }

        addSection("杀鬼子")
        add("杀鬼子列表") { _ in
            let items = try await GameExtrasService.fetchGuiziList()
            return items.map { item in
                "id=\(item.string("id") ?? "") \(item.string("name", "guiziName") ?? "鬼子")"
            }.joined(separator: "\n").ifEmpty("暂无数据")
        }
        add("查询当前血量") { _ in
            let raw = try await GameExtrasService.fetchGuiziNum()
            return "血量 \(raw.string("num") ?? "0") / \(raw.string("maxNum") ?? "0")  倍率 \(raw.string("ratio") ?? "0")"
        }
        add("击杀(新接口)") { [weak self] in
            self?.prompt(title: "击杀鬼子", placeholders: ["guiziId"]) { values in
                self?.action("击杀完成") {
                    let raw = try await GameExtrasService.killJapaneseTwo(guiziId: values[0])
                    return raw.string("goodsName").map { "获得 \($0) × \(raw.string("goodsNum") ?? "1")" } ?? "击杀完成"
                }
            }
            return nil
        }
        add("击杀(旧接口)") { [weak self] in
            self?.prompt(title: "击杀鬼子(旧)", placeholders: ["guiziId"]) { values in
                self?.action("击杀完成") {
                    let raw = try await GameExtrasService.killJapanese(guiziId: values[0])
                    return raw.string("goodsName").map { "获得 \($0)" } ?? "击杀完成"
                }
            }
            return nil
        }
        add("杀鬼子记录") { _ in
            let items = try await GameExtrasService.fetchGuiziRecords()
            return items.prefix(10).map { item in
                "\(item.string("goodsName") ?? "奖励") × \(item.string("goodsNum") ?? "1")  \(item.string("createTime") ?? "")"
            }.joined(separator: "\n").ifEmpty("暂无记录")
        }

        addSection("挖矿 / 捞月湖")
        add("挖矿次数") { [weak self] in
            self?.prompt(title: "类型", placeholders: ["type"]) { values in
                guard let type = Int(values[0]) else { return }
                self?.action("剩余次数") {
                    let num = try await GameExtrasService.fetchExtractNum(type: type)
                    return "剩余 \(num) 次"
                }
            }
            return nil
        }
        add("挖矿次数列表") { _ in
            let items = try await GameExtrasService.fetchExtractList(type: 1)
            return items.map { item in
                "id=\(item.string("id") ?? "") draftNum=\(item.string("draftNum") ?? "") num=\(item.string("num") ?? "")"
            }.joined(separator: "\n").ifEmpty("暂无数据")
        }
        add("挖矿详情") { [weak self] in
            self?.prompt(title: "挖矿详情", placeholders: ["directId", "type"]) { values in
                guard let type = Int(values[1]) else { return }
                self?.action("挖矿详情") {
                    let raw = try await GameExtrasService.fetchMiningDetail(roomId: values[0], type: type)
                    return "剩余次数 \(raw.string("extractNum") ?? "0")  本场 \(raw.string("thisSuperNum") ?? "0")  最大 \(raw.string("minSuperNum") ?? "0")"
                }
            }
            return nil
        }
        add("挖矿奖池") { [weak self] in
            self?.prompt(title: "挖矿奖池", placeholders: ["type"]) { values in
                guard let type = Int(values[0]) else { return }
                self?.action("挖矿奖池") {
                    let items = try await GameExtrasService.fetchMiningJackpot(type: type)
                    return items.prefix(10).map { "\($0.string("name") ?? "奖品") × \($0.string("num", "bl") ?? "0")" }
                        .joined(separator: "\n").ifEmpty("奖池为空")
                }
            }
            return nil
        }
        add("挖矿抽奖") { [weak self] in
            self?.prompt(title: "挖矿抽奖", placeholders: ["directId", "type", "num"]) { values in
                guard let type = Int(values[1]), let num = Int(values[2]) else { return }
                self?.action("挖矿抽奖") {
                    let items = try await GameExtrasService.miningLottery(roomId: values[0], num: num, type: type)
                    return items.map { $0.string("name") ?? "奖品" }.joined(separator: "、").ifEmpty("未中奖")
                }
            }
            return nil
        }
        add("捞月湖奖池") { _ in
            let items = try await GameExtrasService.fetchLakeJackpot()
            return items.prefix(10).map { "\($0.string("name") ?? "奖品") × \($0.string("num", "bl") ?? "0")" }
                .joined(separator: "\n").ifEmpty("奖池为空")
        }
        add("捞月湖抽奖") { [weak self] in
            self?.prompt(title: "捞月湖抽奖", placeholders: ["directId", "num"]) { values in
                guard let num = Int(values[1]) else { return }
                self?.action("捞月湖抽奖") {
                    let items = try await GameExtrasService.lakeLottery(roomId: values[0], num: num)
                    return items.map { $0.string("name") ?? "奖品" }.joined(separator: "、").ifEmpty("未中奖")
                }
            }
            return nil
        }

        addSection("狼人杀身份")
        add("购买身份") { [weak self] in
            self?.prompt(title: "购买狼人杀身份", placeholders: ["identity", "integralNum"]) { values in
                guard let num = Int(values[1]) else { return }
                self?.action("购买成功") {
                    try await GameExtrasService.buyIdentity(identity: values[0], integralNum: num)
                    return nil
                }
            }
            return nil
        }
    }

    private func addSection(_ title: String) {
        let label = UILabel()
        label.text = title
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        stack.addArrangedSubview(label)
    }

    private func add(_ title: String, handler: @escaping () async throws -> String?) {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.body
        button.contentHorizontalAlignment = .leading
        button.setTitleColor(Theme.Color.textPrimary, for: .normal)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = Theme.Metric.cornerMedium
        button.heightAnchor.constraint(equalToConstant: 46).isActive = true
        button.addAction(UIAction { [weak self] _ in
            guard let self, !self.isBusy else { return }
            self.isBusy = true
            Task {
                do {
                    let result = try await handler()
                    await MainActor.run {
                        self.isBusy = false
                        if let result, !result.isEmpty {
                            self.showResult(result)
                        }
                    }
                } catch {
                    await MainActor.run {
                        self.isBusy = false
                        self.showError(error)
                    }
                }
            }
        }, for: .touchUpInside)
        stack.addArrangedSubview(button)
    }

    private func action(_ title: String, operation: @escaping () async throws -> String?) {
        guard !isBusy else { return }
        isBusy = true
        Task {
            do {
                let result = try await operation()
                await MainActor.run {
                    self.isBusy = false
                    self.showToast(result ?? title)
                }
            } catch {
                await MainActor.run {
                    self.isBusy = false
                    self.showError(error)
                }
            }
        }
    }

    private func prompt(title: String, placeholders: [String], completion: @escaping ([String]) -> Void) {
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .alert)
        for placeholder in placeholders {
            alert.addTextField { field in
                field.placeholder = placeholder
                field.keyboardType = placeholder.lowercased().contains("id") ? .default : .numberPad
            }
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak alert] _ in
            let values = (alert?.textFields ?? []).map {
                $0.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            }
            if values.allSatisfy({ !$0.isEmpty }) {
                completion(values)
            }
        })
        present(alert, animated: true)
    }

    private func showResult(_ text: String) {
        let alert = UIAlertController(title: "结果", message: text, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "知道了", style: .default))
        present(alert, animated: true)
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String {
        isEmpty ? fallback : self
    }
}
