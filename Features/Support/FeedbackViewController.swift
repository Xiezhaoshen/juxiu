import UIKit
import PhotosUI

/// 意见反馈(对应 Android `FeedBackActivity`)。
///
/// 流程:加载反馈类型 → 选择类型 → 填写内容(≤300 字) → 可选最多 6 张图 →
/// 逐张上传 → 提交 `feedback/addFeedback`。
///
/// 与 Android 的两处差异:
/// 1. Android 的「联系方式」输入框后端 `FeedbackDTO` 不接收,这里不展示,避免填了丢失
/// 2. Android 在标题栏右上角把「反馈记录」覆盖成了「联系客服」;这里两个入口都保留
final class FeedbackViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let typeTitleLabel = UILabel()
    private let typeHintLabel = UILabel()
    private let typeStack = UIStackView()
    private let retryTypesButton = UIButton(type: .system)

    private let contentTitleLabel = UILabel()
    private let contentContainer = UIView()
    private let textView = UITextView()
    private let placeholderLabel = UILabel()
    private let countLabel = UILabel()

    private let imageHintLabel = UILabel()
    private let imageScrollView = UIScrollView()
    private let imageStack = UIStackView()

    private let submitButton = UIButton(type: .system)

    private var types: [FeedbackTypeOption] = []
    private var typeButtons: [UIButton] = []
    private var selectedTypeIndex: Int?
    private var images: [UIImage] = []
    private var isLoadingTypes = false
    private var isSubmitting = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "意见反馈"
        setupNavigation()
        setupUI()
        loadTypes()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 首次加载失败后,再次进入页面允许自动重试一次
        if types.isEmpty && !isLoadingTypes {
            loadTypes()
        }
    }

    // MARK: - 导航

    private func setupNavigation() {
        let customerServiceItem = UIBarButtonItem(
            title: "联系客服",
            style: .plain,
            target: self,
            action: #selector(openCustomerService)
        )
        let recordsItem = UIBarButtonItem(
            title: "反馈记录",
            style: .plain,
            target: self,
            action: #selector(openRecords)
        )
        navigationItem.rightBarButtonItems = [customerServiceItem, recordsItem]
    }

    // MARK: - 构建

    private func setupUI() {
        scrollView.keyboardDismissMode = .interactive
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 10
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        submitButton.setTitle("提交反馈", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.title
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = 24
        submitButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        submitButton.addTarget(self, action: #selector(submit), for: .touchUpInside)
        submitButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(submitButton)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: submitButton.topAnchor, constant: -12),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16),

            submitButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            submitButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            submitButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])

        buildTypeSection()
        buildContentSection()
        buildImageSection()
    }

    private func buildTypeSection() {
        typeTitleLabel.text = "反馈类型"
        typeTitleLabel.font = Theme.Font.bodyMedium
        typeTitleLabel.textColor = Theme.Color.textPrimary
        contentStack.addArrangedSubview(typeTitleLabel)

        typeHintLabel.text = "正在加载反馈类型…"
        typeHintLabel.font = Theme.Font.footnote
        typeHintLabel.textColor = Theme.Color.textTertiary
        typeHintLabel.numberOfLines = 0
        contentStack.addArrangedSubview(typeHintLabel)

        typeStack.axis = .vertical
        typeStack.spacing = 8
        contentStack.addArrangedSubview(typeStack)

        retryTypesButton.setTitle("重新加载反馈类型", for: .normal)
        retryTypesButton.titleLabel?.font = Theme.Font.footnote
        retryTypesButton.setTitleColor(Theme.Color.brand, for: .normal)
        retryTypesButton.contentHorizontalAlignment = .leading
        retryTypesButton.isHidden = true
        retryTypesButton.addTarget(self, action: #selector(retryTypesTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(retryTypesButton)

        contentStack.setCustomSpacing(18, after: retryTypesButton)
    }

    private func buildContentSection() {
        contentTitleLabel.text = "问题描述"
        contentTitleLabel.font = Theme.Font.bodyMedium
        contentTitleLabel.textColor = Theme.Color.textPrimary
        contentStack.addArrangedSubview(contentTitleLabel)

        contentContainer.backgroundColor = Theme.Color.surface
        contentContainer.layer.cornerRadius = Theme.Metric.cornerMedium
        contentStack.addArrangedSubview(contentContainer)

        textView.font = Theme.Font.body
        textView.textColor = Theme.Color.textPrimary
        textView.backgroundColor = .clear
        textView.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        textView.delegate = self
        textView.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(textView)

        placeholderLabel.text = "请详细描述你遇到的问题（最多 \(FeedbackForm.contentMax) 字）"
        placeholderLabel.font = Theme.Font.body
        placeholderLabel.textColor = Theme.Color.textTertiary
        placeholderLabel.numberOfLines = 0
        placeholderLabel.isUserInteractionEnabled = false
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        textView.addSubview(placeholderLabel)

        countLabel.text = "0/\(FeedbackForm.contentMax)"
        countLabel.font = Theme.Font.caption
        countLabel.textColor = Theme.Color.textTertiary
        countLabel.textAlignment = .right
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        contentContainer.addSubview(countLabel)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: contentContainer.topAnchor, constant: 6),
            textView.leadingAnchor.constraint(equalTo: contentContainer.leadingAnchor, constant: 6),
            textView.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -6),
            textView.heightAnchor.constraint(equalToConstant: 130),

            placeholderLabel.topAnchor.constraint(equalTo: textView.topAnchor, constant: 14),
            placeholderLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor, constant: 15),
            placeholderLabel.trailingAnchor.constraint(equalTo: textView.trailingAnchor, constant: -15),

            countLabel.topAnchor.constraint(equalTo: textView.bottomAnchor, constant: 2),
            countLabel.trailingAnchor.constraint(equalTo: contentContainer.trailingAnchor, constant: -12),
            countLabel.bottomAnchor.constraint(equalTo: contentContainer.bottomAnchor, constant: -8)
        ])

        contentStack.setCustomSpacing(18, after: contentContainer)
    }

    private func buildImageSection() {
        imageHintLabel.text = "上传图片（选填，最多 \(FeedbackForm.imageMax) 张）"
        imageHintLabel.font = Theme.Font.footnote
        imageHintLabel.textColor = Theme.Color.textTertiary
        contentStack.addArrangedSubview(imageHintLabel)

        imageScrollView.showsHorizontalScrollIndicator = false
        imageScrollView.heightAnchor.constraint(equalToConstant: 72).isActive = true
        contentStack.addArrangedSubview(imageScrollView)

        imageStack.axis = .horizontal
        imageStack.spacing = 8
        imageStack.alignment = .center
        imageStack.translatesAutoresizingMaskIntoConstraints = false
        imageScrollView.addSubview(imageStack)

        NSLayoutConstraint.activate([
            imageStack.topAnchor.constraint(equalTo: imageScrollView.contentLayoutGuide.topAnchor),
            imageStack.bottomAnchor.constraint(equalTo: imageScrollView.contentLayoutGuide.bottomAnchor),
            imageStack.leadingAnchor.constraint(equalTo: imageScrollView.contentLayoutGuide.leadingAnchor),
            imageStack.trailingAnchor.constraint(equalTo: imageScrollView.contentLayoutGuide.trailingAnchor),
            imageStack.heightAnchor.constraint(equalTo: imageScrollView.frameLayoutGuide.heightAnchor)
        ])

        updateImageGrid()
    }

    // MARK: - 反馈类型

    private func loadTypes() {
        guard !isLoadingTypes else { return }
        isLoadingTypes = true
        retryTypesButton.isHidden = true
        typeHintLabel.isHidden = false
        typeHintLabel.text = "正在加载反馈类型…"
        typeStack.isHidden = true

        Task {
            do {
                let list = try await SupportService.fetchFeedbackTypes()
                await MainActor.run {
                    self.isLoadingTypes = false
                    self.types = list
                    self.selectedTypeIndex = list.isEmpty ? nil : 0
                    self.typeStack.isHidden = list.isEmpty
                    self.typeHintLabel.isHidden = !list.isEmpty
                    if list.isEmpty {
                        self.typeHintLabel.text = "暂无反馈类型"
                    }
                    self.rebuildTypeButtons()
                }
            } catch {
                await MainActor.run {
                    self.isLoadingTypes = false
                    self.types = []
                    self.selectedTypeIndex = nil
                    self.typeStack.isHidden = true
                    self.typeHintLabel.isHidden = false
                    self.typeHintLabel.text = "反馈类型加载失败，请点击下方重试"
                    self.retryTypesButton.isHidden = false
                    self.showError(error)
                }
            }
        }
    }

    @objc private func retryTypesTapped() {
        loadTypes()
    }

    private func rebuildTypeButtons() {
        typeStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        typeButtons.removeAll()

        guard !types.isEmpty else { return }

        var row = makeTypeRow()
        for (index, type) in types.enumerated() {
            let button = UIButton(type: .custom)
            button.setTitle(type.name, for: .normal)
            button.titleLabel?.font = Theme.Font.footnote
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.setTitleColor(Theme.Color.textSecondary, for: .normal)
            button.backgroundColor = Theme.Color.surfaceElevated
            button.layer.cornerRadius = 8
            button.tag = index
            button.heightAnchor.constraint(equalToConstant: 36).isActive = true
            button.addTarget(self, action: #selector(typeTapped(_:)), for: .touchUpInside)
            row.addArrangedSubview(button)
            typeButtons.append(button)

            if row.arrangedSubviews.count == 3 || index == types.count - 1 {
                // 不足 3 个的末行补空视图,保持和 Android 三列网格一致的列宽
                while row.arrangedSubviews.count < 3 {
                    row.addArrangedSubview(UIView())
                }
                typeStack.addArrangedSubview(row)
                row = makeTypeRow()
            }
        }

        applyTypeSelection()
    }

    private func makeTypeRow() -> UIStackView {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        return row
    }

    @objc private func typeTapped(_ sender: UIButton) {
        guard types.indices.contains(sender.tag) else { return }
        selectedTypeIndex = sender.tag
        applyTypeSelection()
    }

    private func applyTypeSelection() {
        for (index, button) in typeButtons.enumerated() {
            let selected = index == selectedTypeIndex
            button.backgroundColor = selected ? Theme.Color.brand : Theme.Color.surfaceElevated
            button.setTitleColor(selected ? .white : Theme.Color.textSecondary, for: .normal)
        }
    }

    // MARK: - 图片

    private func updateImageGrid() {
        imageStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, image) in images.enumerated() {
            let container = UIView()
            container.backgroundColor = Theme.Color.surface
            container.layer.cornerRadius = Theme.Metric.cornerSmall
            container.clipsToBounds = true
            container.widthAnchor.constraint(equalToConstant: 64).isActive = true
            container.heightAnchor.constraint(equalToConstant: 64).isActive = true

            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(imageView)

            let deleteButton = UIButton(type: .custom)
            deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
            deleteButton.tintColor = .white
            deleteButton.backgroundColor = Theme.Color.scrim(0.55)
            deleteButton.layer.cornerRadius = 10
            deleteButton.tag = index
            deleteButton.addTarget(self, action: #selector(removeImage(_:)), for: .touchUpInside)
            deleteButton.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(deleteButton)

            NSLayoutConstraint.activate([
                imageView.topAnchor.constraint(equalTo: container.topAnchor),
                imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor),

                deleteButton.topAnchor.constraint(equalTo: container.topAnchor, constant: 2),
                deleteButton.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -2),
                deleteButton.widthAnchor.constraint(equalToConstant: 20),
                deleteButton.heightAnchor.constraint(equalToConstant: 20)
            ])

            imageStack.addArrangedSubview(container)
        }

        if images.count < FeedbackForm.imageMax {
            let addButton = UIButton(type: .system)
            addButton.setTitle("+", for: .normal)
            addButton.titleLabel?.font = UIFont.systemFont(ofSize: 26, weight: .light)
            addButton.setTitleColor(Theme.Color.textTertiary, for: .normal)
            addButton.backgroundColor = Theme.Color.surface
            addButton.layer.cornerRadius = Theme.Metric.cornerSmall
            addButton.widthAnchor.constraint(equalToConstant: 64).isActive = true
            addButton.heightAnchor.constraint(equalToConstant: 64).isActive = true
            addButton.addTarget(self, action: #selector(pickImages), for: .touchUpInside)
            imageStack.addArrangedSubview(addButton)
        }
    }

    @objc private func removeImage(_ sender: UIButton) {
        guard images.indices.contains(sender.tag) else { return }
        images.remove(at: sender.tag)
        updateImageGrid()
    }

    @objc private func pickImages() {
        let remaining = FeedbackForm.imageMax - images.count
        guard remaining > 0 else {
            showToast("最多上传 \(FeedbackForm.imageMax) 张图片")
            return
        }

        var configuration = PHPickerConfiguration()
        configuration.selectionLimit = remaining
        configuration.filter = .images

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    // MARK: - 提交

    @objc private func submit() {
        guard !isSubmitting else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        view.endEditing(true)

        guard let selectedTypeIndex, types.indices.contains(selectedTypeIndex) else {
            showToast(FeedbackForm.Problem.typeMissing.message)
            return
        }

        var draft = FeedbackForm.Draft()
        draft.typeId = types[selectedTypeIndex].id
        draft.content = textView.text ?? ""
        // 先用占位数量过校验;真正的图片地址在上传完成后回填
        draft.imageURLs = Array(repeating: "pending", count: images.count)

        if let problem = FeedbackForm.validate(draft) {
            showToast(problem.message)
            return
        }

        let uploadingImages = images
        isSubmitting = true
        showLoading(uploadingImages.isEmpty ? "提交中" : "上传中 0/\(uploadingImages.count)")

        Task {
            do {
                var urls: [String] = []
                for (index, image) in uploadingImages.enumerated() {
                    await MainActor.run {
                        self.updateLoadingText("上传中 \(index + 1)/\(uploadingImages.count)")
                    }
                    guard let data = image.jpegData(compressionQuality: 0.8) else { continue }
                    let url = try await Uploader.uploadImage(data, fileName: "feedback_\(index).jpg")
                    urls.append(url)
                }

                var finalDraft = FeedbackForm.Draft()
                finalDraft.typeId = draft.typeId
                finalDraft.content = draft.content
                finalDraft.imageURLs = urls
                try await SupportService.submitFeedback(finalDraft)

                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showSubmittedAlert()
                }
            } catch {
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func updateLoadingText(_ text: String) {
        hideLoading()
        showLoading(text)
    }

    private func showSubmittedAlert() {
        let alert = UIAlertController(
            title: "提示",
            message: "平台收到反馈后，会尽快进行处理",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "确定", style: .default) { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        present(alert, animated: true)
    }

    // MARK: - 导航动作

    @objc private func openCustomerService() {
        navigationController?.pushViewController(CustomerServiceViewController(), animated: true)
    }

    @objc private func openRecords() {
        navigationController?.pushViewController(FeedbackRecordViewController(), animated: true)
    }
}

// MARK: - 文本输入

extension FeedbackViewController: UITextViewDelegate {

    func textViewDidChange(_ textView: UITextView) {
        if textView.text.count > FeedbackForm.contentMax {
            textView.text = String(textView.text.prefix(FeedbackForm.contentMax))
        }
        placeholderLabel.isHidden = !textView.text.isEmpty
        countLabel.text = "\(textView.text.count)/\(FeedbackForm.contentMax)"
    }
}

// MARK: - 图片选择

extension FeedbackViewController: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard !results.isEmpty else { return }

        let group = DispatchGroup()
        var loaded: [UIImage] = []
        let lock = NSLock()

        for result in results {
            guard result.itemProvider.canLoadObject(ofClass: UIImage.self) else { continue }
            group.enter()
            result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                if let image = object as? UIImage {
                    lock.lock()
                    loaded.append(image)
                    lock.unlock()
                }
                group.leave()
            }
        }

        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            let capacity = FeedbackForm.imageMax - self.images.count
            self.images.append(contentsOf: loaded.prefix(max(0, capacity)))
            self.updateImageGrid()
        }
    }
}
