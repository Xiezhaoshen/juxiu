import UIKit
import PhotosUI

/// 举报页。对应安卓 `ReportActivity`:
/// 选举报原因(后端 `queryReportReason`) + 补充说明 + 最多 4 张图片,
/// 提交 `report/report`。
final class ReportViewController: BaseViewController {

    private let type: ReportTargetType
    private let targetUserId: String
    private let resourceId: String?

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let reasonsStack = UIStackView()
    private let contentView = UITextView()
    private let placeholderLabel = UILabel()
    private let imageStack = UIStackView()
    private let submitButton = WithdrawUI.primaryButton(title: "提交举报")

    private var reasons: [ReportReason] = []
    private var selectedReasonId: String?
    private var reasonButtons: [UIButton] = []
    private var images: [UIImage] = []
    private var isLoading = false
    private var isSubmitting = false

    init(type: ReportTargetType, userId: String, resourceId: String? = nil) {
        self.type = type
        self.targetUserId = userId
        self.resourceId = resourceId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "举报\(type.title)"
        setupUI()
        loadReasons()
        updateImageGrid()
    }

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
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 16),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 16),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("举报原因"))

        reasonsStack.axis = .vertical
        reasonsStack.spacing = 8
        contentStack.addArrangedSubview(reasonsStack)

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("补充说明（选填）"))

        let textContainer = UIView()
        textContainer.backgroundColor = Theme.Color.surface
        textContainer.layer.cornerRadius = Theme.Metric.cornerMedium

        contentView.font = Theme.Font.body
        contentView.textColor = Theme.Color.textPrimary
        contentView.backgroundColor = .clear
        contentView.isScrollEnabled = false
        contentView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        contentView.delegate = self
        contentView.translatesAutoresizingMaskIntoConstraints = false
        textContainer.addSubview(contentView)

        placeholderLabel.text = "请描述具体情况…"
        placeholderLabel.font = Theme.Font.body
        placeholderLabel.textColor = Theme.Color.textTertiary
        placeholderLabel.isUserInteractionEnabled = false
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        textContainer.addSubview(placeholderLabel)

        NSLayoutConstraint.activate([
            contentView.topAnchor.constraint(equalTo: textContainer.topAnchor),
            contentView.leadingAnchor.constraint(equalTo: textContainer.leadingAnchor),
            contentView.trailingAnchor.constraint(equalTo: textContainer.trailingAnchor),
            contentView.bottomAnchor.constraint(equalTo: textContainer.bottomAnchor),
            contentView.heightAnchor.constraint(greaterThanOrEqualToConstant: 110),
            placeholderLabel.topAnchor.constraint(equalTo: textContainer.topAnchor, constant: 10),
            placeholderLabel.leadingAnchor.constraint(equalTo: textContainer.leadingAnchor, constant: 13)
        ])
        contentStack.addArrangedSubview(textContainer)

        contentStack.addArrangedSubview(WithdrawUI.sectionTitle("图片（最多 \(ReportValidator.maxImages) 张）"))
        let imageScroll = UIScrollView()
        imageScroll.showsHorizontalScrollIndicator = false
        imageScroll.translatesAutoresizingMaskIntoConstraints = false
        contentStack.addArrangedSubview(imageScroll)

        imageStack.axis = .horizontal
        imageStack.spacing = 8
        imageStack.translatesAutoresizingMaskIntoConstraints = false
        imageScroll.addSubview(imageStack)

        NSLayoutConstraint.activate([
            imageScroll.heightAnchor.constraint(equalToConstant: 80),
            imageStack.topAnchor.constraint(equalTo: imageScroll.contentLayoutGuide.topAnchor),
            imageStack.bottomAnchor.constraint(equalTo: imageScroll.contentLayoutGuide.bottomAnchor),
            imageStack.leadingAnchor.constraint(equalTo: imageScroll.contentLayoutGuide.leadingAnchor),
            imageStack.trailingAnchor.constraint(equalTo: imageScroll.contentLayoutGuide.trailingAnchor),
            imageStack.heightAnchor.constraint(equalTo: imageScroll.frameLayoutGuide.heightAnchor)
        ])

        submitButton.addTarget(self, action: #selector(submitTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(submitButton)
    }

    // MARK: - 原因

    private func loadReasons() {
        guard !isLoading else { return }
        isLoading = true
        Task {
            do {
                let reasons = try await ReportService.fetchReasons()
                await MainActor.run {
                    self.isLoading = false
                    self.reasons = reasons
                    self.selectedReasonId = reasons.first?.id
                    self.renderReasons()
                }
            } catch {
                await MainActor.run {
                    self.isLoading = false
                    self.showError(error)
                }
            }
        }
    }

    private func renderReasons() {
        reasonsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        reasonButtons = []

        if reasons.isEmpty {
            let label = UILabel()
            label.text = "举报原因加载失败，请稍后重试"
            label.font = Theme.Font.footnote
            label.textColor = Theme.Color.textTertiary
            reasonsStack.addArrangedSubview(label)
            return
        }

        var rowStack: UIStackView?
        for (index, reason) in reasons.enumerated() {
            if index % 3 == 0 {
                let row = UIStackView()
                row.axis = .horizontal
                row.spacing = 8
                row.distribution = .fillEqually
                reasonsStack.addArrangedSubview(row)
                rowStack = row
            }
            let button = UIButton(type: .system)
            button.setTitle(reason.name, for: .normal)
            button.titleLabel?.font = Theme.Font.footnote
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.tag = index
            button.heightAnchor.constraint(equalToConstant: 34).isActive = true
            button.layer.cornerRadius = 17
            button.addTarget(self, action: #selector(reasonTapped(_:)), for: .touchUpInside)
            rowStack?.addArrangedSubview(button)
            reasonButtons.append(button)
        }
        updateReasonButtons()
    }

    @objc private func reasonTapped(_ sender: UIButton) {
        guard reasons.indices.contains(sender.tag) else { return }
        selectedReasonId = reasons[sender.tag].id
        updateReasonButtons()
    }

    private func updateReasonButtons() {
        for (index, button) in reasonButtons.enumerated() {
            let selected = reasons.indices.contains(index) && reasons[index].id == selectedReasonId
            button.backgroundColor = selected ? Theme.Color.brand : Theme.Color.surface
            button.setTitleColor(selected ? .white : Theme.Color.textPrimary, for: .normal)
        }
    }

    // MARK: - 图片

    private func updateImageGrid() {
        imageStack.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, image) in images.enumerated() {
            let container = UIView()
            container.translatesAutoresizingMaskIntoConstraints = false
            container.widthAnchor.constraint(equalToConstant: 72).isActive = true
            container.heightAnchor.constraint(equalToConstant: 72).isActive = true

            let imageView = UIImageView(image: image)
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.layer.cornerRadius = 8
            imageView.translatesAutoresizingMaskIntoConstraints = false

            let remove = UIButton(type: .system)
            remove.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
            remove.tintColor = .white
            remove.tag = index
            remove.addTarget(self, action: #selector(removeImage(_:)), for: .touchUpInside)
            remove.translatesAutoresizingMaskIntoConstraints = false

            container.addSubview(imageView)
            container.addSubview(remove)
            NSLayoutConstraint.activate([
                imageView.topAnchor.constraint(equalTo: container.topAnchor),
                imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                imageView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                remove.topAnchor.constraint(equalTo: container.topAnchor, constant: -6),
                remove.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: 6),
                remove.widthAnchor.constraint(equalToConstant: 24),
                remove.heightAnchor.constraint(equalToConstant: 24)
            ])
            imageStack.addArrangedSubview(container)
        }

        if images.count < ReportValidator.maxImages {
            let add = UIButton(type: .system)
            add.setTitle("＋", for: .normal)
            add.titleLabel?.font = UIFont.systemFont(ofSize: 26)
            add.setTitleColor(Theme.Color.textSecondary, for: .normal)
            add.backgroundColor = Theme.Color.surface
            add.layer.cornerRadius = 8
            add.addTarget(self, action: #selector(pickImages), for: .touchUpInside)
            add.widthAnchor.constraint(equalToConstant: 72).isActive = true
            add.heightAnchor.constraint(equalToConstant: 72).isActive = true
            imageStack.addArrangedSubview(add)
        }
    }

    @objc private func removeImage(_ sender: UIButton) {
        guard images.indices.contains(sender.tag) else { return }
        images.remove(at: sender.tag)
        updateImageGrid()
    }

    @objc private func pickImages() {
        let remaining = ReportValidator.maxImages - images.count
        guard remaining > 0 else { return }
        var configuration = PHPickerConfiguration()
        configuration.selectionLimit = remaining
        configuration.filter = .images
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    // MARK: - 提交

    @objc private func submitTapped() {
        view.endEditing(true)
        guard !isSubmitting else { return }
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let content = contentView.text ?? ""
        if let message = ReportValidator.validate(reasonId: selectedReasonId, content: content) {
            showToast(message)
            return
        }
        guard let reasonId = selectedReasonId else { return }

        let uploading = images
        isSubmitting = true
        submitButton.isEnabled = false
        showLoading(uploading.isEmpty ? "提交中" : "上传中 0/\(uploading.count)")

        Task {
            do {
                var urls: [String] = []
                for (index, image) in uploading.enumerated() {
                    await MainActor.run {
                        self.updateLoadingText("上传中 \(index + 1)/\(uploading.count)")
                    }
                    guard let data = image.jpegData(compressionQuality: 0.8) else { continue }
                    let url = try await Uploader.uploadImage(data, fileName: "report_\(index).jpg")
                    urls.append(url)
                }

                try await ReportService.submit(type: type,
                                               userId: targetUserId,
                                               resourceId: resourceId,
                                               reasonId: reasonId,
                                               content: content,
                                               imageURLs: urls)
                await MainActor.run {
                    self.isSubmitting = false
                    self.hideLoading()
                    self.showSubmitted()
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

    private func updateLoadingText(_ text: String) {
        hideLoading()
        showLoading(text)
    }

    private func showSubmitted() {
        let alert = UIAlertController(title: "提交成功", message: "平台会尽快处理你的举报",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "确认", style: .default) { [weak self] _ in
            self?.navigationController?.popViewController(animated: true)
        })
        present(alert, animated: true)
    }
}

extension ReportViewController: UITextViewDelegate {

    func textViewDidChange(_ textView: UITextView) {
        placeholderLabel.isHidden = !textView.text.isEmpty
    }
}

extension ReportViewController: PHPickerViewControllerDelegate {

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
            let capacity = ReportValidator.maxImages - self.images.count
            self.images.append(contentsOf: loaded.prefix(max(0, capacity)))
            self.updateImageGrid()
        }
    }
}
