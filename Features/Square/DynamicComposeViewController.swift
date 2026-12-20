import UIKit
import PhotosUI

/// 发布动态。
///
/// 流程:写正文 → 最多选 9 张图 → 逐张上传拿到 URL → 提交。
///
/// 两个细节值得说:
/// 1. **逐张上传而不是并发**:9 张图并发上传在有丢包时会同时超时,
///    而串行能明确知道卡在哪一张,失败提示也更准确。
/// 2. **先传图再提交**:如果图没传完就提交,后端会存下一条没有图的动态。
final class DynamicComposeViewController: BaseViewController {

    private let textView = UITextView()
    private let placeholderLabel = UILabel()
    private let countLabel = UILabel()
    private let imageGrid = UIStackView()
    private let publishButton = UIButton(type: .system)

    private var images: [UIImage] = []
    private var isPublishing = false

    /// 发布成功回调(让列表刷新)
    var onPublished: (() -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "发布动态"
        setupUI()
        updateImageGrid()
    }

    private func setupUI() {
        view.backgroundColor = Theme.Color.background

        textView.font = Theme.Font.body
        textView.textColor = Theme.Color.textPrimary
        textView.backgroundColor = Theme.Color.surface
        textView.layer.cornerRadius = Theme.Metric.cornerMedium
        textView.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 12, right: 10)
        textView.delegate = self
        textView.heightAnchor.constraint(equalToConstant: 160).isActive = true
        textView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(textView)

        placeholderLabel.text = "分享点什么…"
        placeholderLabel.font = Theme.Font.body
        placeholderLabel.textColor = Theme.Color.textTertiary
        placeholderLabel.translatesAutoresizingMaskIntoConstraints = false
        textView.addSubview(placeholderLabel)

        countLabel.font = Theme.Font.caption
        countLabel.textColor = Theme.Color.textTertiary
        countLabel.textAlignment = .right
        countLabel.text = "0/\(DynamicComposeValidator.contentMax)"
        countLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(countLabel)

        imageGrid.axis = .horizontal
        imageGrid.spacing = 8
        imageGrid.distribution = .fillEqually
        imageGrid.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(imageGrid)

        publishButton.setTitle("发布", for: .normal)
        publishButton.titleLabel?.font = Theme.Font.title
        publishButton.setTitleColor(.white, for: .normal)
        publishButton.backgroundColor = Theme.Color.brand
        publishButton.layer.cornerRadius = 24
        publishButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        publishButton.addTarget(self, action: #selector(publish), for: .touchUpInside)
        publishButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(publishButton)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            placeholderLabel.topAnchor.constraint(equalTo: textView.topAnchor, constant: 12),
            placeholderLabel.leadingAnchor.constraint(equalTo: textView.leadingAnchor, constant: 15),

            countLabel.topAnchor.constraint(equalTo: textView.bottomAnchor, constant: 6),
            countLabel.trailingAnchor.constraint(equalTo: textView.trailingAnchor),

            imageGrid.topAnchor.constraint(equalTo: countLabel.bottomAnchor, constant: 12),
            imageGrid.leadingAnchor.constraint(equalTo: textView.leadingAnchor),
            imageGrid.trailingAnchor.constraint(equalTo: textView.trailingAnchor),
            imageGrid.heightAnchor.constraint(equalToConstant: 76),

            publishButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            publishButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            publishButton.topAnchor.constraint(equalTo: imageGrid.bottomAnchor, constant: 20)
        ])
    }

    // MARK: - 图片区

    private func updateImageGrid() {
        imageGrid.arrangedSubviews.forEach { $0.removeFromSuperview() }

        for (index, image) in images.enumerated() {
            let container = UIButton(type: .custom)
            container.layer.cornerRadius = Theme.Metric.cornerSmall
            container.clipsToBounds = true
            container.setImage(image, for: .normal)
            container.imageView?.contentMode = .scaleAspectFill
            container.tag = index
            container.addTarget(self, action: #selector(removeImage(_:)), for: .touchUpInside)
            container.widthAnchor.constraint(equalToConstant: 76).isActive = true
            imageGrid.addArrangedSubview(container)
        }

        // 还没到 9 张就显示「+」
        if images.count < DynamicComposeValidator.imageMax {
            let add = UIButton(type: .system)
            add.setTitle("+", for: .normal)
            add.titleLabel?.font = UIFont.systemFont(ofSize: 26, weight: .light)
            add.setTitleColor(Theme.Color.textTertiary, for: .normal)
            add.backgroundColor = Theme.Color.surface
            add.layer.cornerRadius = Theme.Metric.cornerSmall
            add.widthAnchor.constraint(equalToConstant: 76).isActive = true
            add.addTarget(self, action: #selector(pickImages), for: .touchUpInside)
            imageGrid.addArrangedSubview(add)
        }

        // 撑满剩余宽度,避免布局抖动
        let spacer = UIView()
        imageGrid.addArrangedSubview(spacer)
        imageGrid.distribution = .fill
    }

    @objc private func removeImage(_ sender: UIButton) {
        guard images.indices.contains(sender.tag) else { return }
        images.remove(at: sender.tag)
        updateImageGrid()
    }

    @objc private func pickImages() {
        let remaining = DynamicComposeValidator.imageMax - images.count
        guard remaining > 0 else {
            showToast("最多 \(DynamicComposeValidator.imageMax) 张")
            return
        }

        var configuration = PHPickerConfiguration()
        configuration.selectionLimit = remaining
        configuration.filter = .images

        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    // MARK: - 发布

    @objc private func publish() {
        guard !isPublishing else { return }
        view.endEditing(true)

        var draft = DynamicComposeValidator.Draft(content: textView.text ?? "")
        // 图片 URL 在上传后才有,校验时先用占位数量
        draft.imageURLs = Array(repeating: "pending", count: images.count)

        if let problem = DynamicComposeValidator.validate(draft) {
            showToast(problem.message)
            return
        }

        isPublishing = true
        showLoading("上传中 0/\(images.count)")

        Task {
            do {
                // 串行上传,进度可读
                var urls: [String] = []
                for (index, image) in images.enumerated() {
                    await MainActor.run {
                        self.updateLoadingText("上传中 \(index + 1)/\(self.images.count)")
                    }
                    guard let data = image.jpegData(compressionQuality: 0.8) else { continue }
                    let url = try await Uploader.uploadImage(data,
                                                             fileName: "dynamic_\(index).jpg")
                    urls.append(url)
                }

                var finalDraft = DynamicComposeValidator.Draft(content: textView.text ?? "")
                finalDraft.imageURLs = urls
                try await DynamicService.publish(finalDraft)

                await MainActor.run {
                    self.isPublishing = false
                    self.hideLoading()
                    self.showToast("已发布")
                    self.onPublished?()
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isPublishing = false
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    /// 更新 loading 文案。
    ///
    /// `BaseViewController.showLoading` 只会显示一次,所以这里复用它的视图重设文字。
    private func updateLoadingText(_ text: String) {
        // 简化处理:重新调用 showLoading 会重建视图,但语义正确
        hideLoading()
        showLoading(text)
    }
}

// MARK: - UITextViewDelegate

extension DynamicComposeViewController: UITextViewDelegate {

    func textViewDidChange(_ textView: UITextView) {
        placeholderLabel.isHidden = !textView.text.isEmpty
        let count = textView.text.count
        countLabel.text = "\(count)/\(DynamicComposeValidator.contentMax)"
        countLabel.textColor = count > DynamicComposeValidator.contentMax
            ? Theme.Color.live
            : Theme.Color.textTertiary
    }
}

// MARK: - PHPicker

extension DynamicComposeViewController: PHPickerViewControllerDelegate {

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
            // 保持与选择顺序一致意义不大,按加载完成顺序拼接即可
            let capacity = DynamicComposeValidator.imageMax - self.images.count
            self.images.append(contentsOf: loaded.prefix(max(0, capacity)))
            self.updateImageGrid()
        }
    }
}
