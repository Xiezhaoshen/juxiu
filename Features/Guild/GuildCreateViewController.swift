import UIKit

/// 创建公会。
///
/// 表单字段与后端 `UnionDTO` 一一对应(`name` / `avatar` / `anchorNum` /
/// `linkman` / `contactWay` / `intro` / `type`)。
///
/// 头像走 `Uploader` 先上传拿到 URL,再随表单提交 —— 这是唯一需要网络两次的字段,
/// 所以放在选图之后立刻上传,避免提交时才发现失败。
final class GuildCreateViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let avatarButton = UIButton(type: .system)
    private let avatarPreview = UIImageView()
    private let nameField = UITextField()
    private let anchorField = UITextField()
    private let linkmanField = UITextField()
    private let contactField = UITextField()
    private let introView = UITextView()
    private let typeControl = UISegmentedControl(items: GuildFormValidator.Kind.allCases.map(\.title))
    private let submitButton = UIButton(type: .system)

    private var form = GuildFormValidator.Form()
    private var isUploadingAvatar = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "创建公会"
        setupUI()
    }

    // MARK: - 构建

    private func setupUI() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.spacing = 14
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        // 头像
        let avatarRow = UIStackView()
        avatarRow.axis = .horizontal
        avatarRow.spacing = 14

        avatarPreview.contentMode = .scaleAspectFill
        avatarPreview.clipsToBounds = true
        avatarPreview.layer.cornerRadius = 32
        avatarPreview.backgroundColor = Theme.Color.surfaceElevated
        avatarPreview.translatesAutoresizingMaskIntoConstraints = false
        avatarPreview.widthAnchor.constraint(equalToConstant: 64).isActive = true
        avatarPreview.heightAnchor.constraint(equalToConstant: 64).isActive = true

        avatarButton.setTitle("上传公会头像", for: .normal)
        avatarButton.titleLabel?.font = Theme.Font.footnote
        avatarButton.setTitleColor(Theme.Color.brand, for: .normal)
        avatarButton.contentHorizontalAlignment = .left
        avatarButton.addTarget(self, action: #selector(pickAvatar), for: .touchUpInside)

        avatarRow.addArrangedSubview(avatarPreview)
        avatarRow.addArrangedSubview(avatarButton)
        contentStack.addArrangedSubview(avatarRow)

        configure(nameField, placeholder: "公会名称(必填,最多 20 字)")
        configure(anchorField, placeholder: "主播人数(必填,1~10000)", keyboard: .numberPad)
        configure(linkmanField, placeholder: "联系人(必填)")
        configure(contactField, placeholder: "联系方式(必填,手机/微信均可)")

        contentStack.addArrangedSubview(nameField)
        contentStack.addArrangedSubview(anchorField)
        contentStack.addArrangedSubview(linkmanField)
        contentStack.addArrangedSubview(contactField)

        let typeLabel = UILabel()
        typeLabel.text = "公会类型"
        typeLabel.font = Theme.Font.footnote
        typeLabel.textColor = Theme.Color.textTertiary
        contentStack.addArrangedSubview(typeLabel)

        typeControl.selectedSegmentIndex = 0
        typeControl.selectedSegmentTintColor = Theme.Color.brand
        typeControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        typeControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        typeControl.heightAnchor.constraint(equalToConstant: 32).isActive = true
        contentStack.addArrangedSubview(typeControl)

        introView.font = Theme.Font.body
        introView.textColor = Theme.Color.textPrimary
        introView.backgroundColor = Theme.Color.surface
        introView.layer.cornerRadius = Theme.Metric.cornerMedium
        introView.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        introView.heightAnchor.constraint(equalToConstant: 110).isActive = true
        contentStack.addArrangedSubview(introView)

        let introHint = UILabel()
        introHint.text = "公会简介(必填,最多 200 字)"
        introHint.font = Theme.Font.caption
        introHint.textColor = Theme.Color.textTertiary
        contentStack.addArrangedSubview(introHint)

        submitButton.setTitle("提交申请", for: .normal)
        submitButton.titleLabel?.font = Theme.Font.title
        submitButton.setTitleColor(.white, for: .normal)
        submitButton.backgroundColor = Theme.Color.brand
        submitButton.layer.cornerRadius = 24
        submitButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        submitButton.addTarget(self, action: #selector(submit), for: .touchUpInside)
        contentStack.addArrangedSubview(submitButton)

        let notice = UILabel()
        notice.font = Theme.Font.caption
        notice.textColor = Theme.Color.textTertiary
        notice.numberOfLines = 0
        notice.text = "提交后进入人工审核。审核通过后公会才会出现在公会列表里,期间可以修改资料。"
        contentStack.addArrangedSubview(notice)
    }

    private func configure(_ field: UITextField, placeholder: String, keyboard: UIKeyboardType = .default) {
        field.keyboardType = keyboard
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.autocapitalizationType = .none
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    // MARK: - 头像

    @objc private func pickAvatar() {
        guard !isUploadingAvatar else { return }

        let picker = UIImagePickerController()
        picker.sourceType = .photoLibrary
        picker.delegate = self
        picker.allowsEditing = true
        present(picker, animated: true)
    }

    private func uploadAvatar(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.8) else {
            showToast("图片处理失败")
            return
        }

        isUploadingAvatar = true
        avatarButton.setTitle("上传中…", for: .normal)
        avatarButton.isEnabled = false

        Task {
            do {
                let url = try await Uploader.uploadImage(data)
                await MainActor.run {
                    self.form.avatar = url
                    self.avatarPreview.image = image
                    self.avatarButton.setTitle("已上传,点击可更换", for: .normal)
                    self.avatarButton.isEnabled = true
                    self.isUploadingAvatar = false
                }
            } catch {
                await MainActor.run {
                    self.avatarButton.setTitle("上传公会头像", for: .normal)
                    self.avatarButton.isEnabled = true
                    self.isUploadingAvatar = false
                    self.showError(error)
                }
            }
        }
    }

    // MARK: - 提交

    @objc private func submit() {
        view.endEditing(true)

        // 把表单控件读进 form
        form.name = nameField.text ?? ""
        form.anchorNumText = anchorField.text ?? ""
        form.linkman = linkmanField.text ?? ""
        form.contactWay = contactField.text ?? ""
        form.intro = introView.text ?? ""
        form.kind = GuildFormValidator.Kind(rawValue: typeControl.selectedSegmentIndex + 1) ?? .video

        if let problem = GuildFormValidator.validate(form) {
            showToast(problem.message)
            return
        }

        showLoading("提交中")
        Task {
            do {
                try await GuildService.create(form: form)
                await MainActor.run {
                    hideLoading()
                    showToast("已提交,等待审核")
                    navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    hideLoading()
                    showError(error)
                }
            }
        }
    }
}

// MARK: - 选图回调

extension GuildCreateViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

    func imagePickerController(_ picker: UIImagePickerController,
                               didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
        picker.dismiss(animated: true)

        let image = (info[.editedImage] as? UIImage) ?? (info[.originalImage] as? UIImage)
        guard let image else { return }
        uploadAvatar(image)
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
        picker.dismiss(animated: true)
    }
}
