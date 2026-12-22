import UIKit

/// 资料编辑。
///
/// 对应 Android `user-lib/activity/PersonalNewActivity`(完整资料编辑页),
/// 并把 `EditNameActivity` / `EditSignActivity` / `PersonalProfileActivity` /
/// `CharacterLabelActivity` / `VoiceIntroActivity` / 相册入口串成一条可用链路。
///
/// 保存走 `user/userExtend/saveUserInfo`,参数严格对应 `UserDTO`:
/// `nickname` / `avatar` / `signature` / `stature` / `weight` /
/// `speciality` / `interestTagIds`。
///
/// 未在本页实现(见最终报告):
/// - 性别修改:Android 走付费改性别 `OrderPayActivity`,不在本次范围
/// - 生日 / 地区:接口均存在,但本页先聚焦本次资料编辑与社交关系范围
final class ProfileEditViewController: BaseViewController {

    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()

    private let avatarView = UIImageView()
    private let changeAvatarButton = UIButton(type: .system)

    private let nicknameField = UITextField()
    private let signatureView = UITextView()
    private let signaturePlaceholder = UILabel()
    private let signatureCounter = UILabel()
    private let heightField = UITextField()
    private let weightField = UITextField()
    private let specialityField = UITextField()

    private let interestDetailLabel = UILabel()
    private let voiceDetailLabel = UILabel()
    private let albumDetailLabel = UILabel()
    private let birthdayDetailLabel = UILabel()
    private let regionDetailLabel = UILabel()

    private let saveButton = UIButton(type: .system)

    private var info: ProfileEditInfo?
    private var interestTagIds: [String] = []
    private var selectedAvatarURL: String = ""
    private var isUploadingAvatar = false
    private var isSaving = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "编辑资料"
        setupUI()
        Task { await load() }
    }

    // MARK: - 构建

    private func setupUI() {
        scrollView.keyboardDismissMode = .interactive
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
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 20),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        buildAvatarRow()
        buildFieldSection()
        buildEntrySection()
        buildSaveButton()
    }

    private func buildAvatarRow() {
        let row = UIStackView()
        row.axis = .horizontal
        row.spacing = 16
        row.alignment = .center

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 36
        avatarView.backgroundColor = Theme.Color.surfaceElevated
        avatarView.isUserInteractionEnabled = true
        avatarView.addGestureRecognizer(
            UITapGestureRecognizer(target: self, action: #selector(showAvatarPicker))
        )
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        avatarView.widthAnchor.constraint(equalToConstant: 72).isActive = true
        avatarView.heightAnchor.constraint(equalToConstant: 72).isActive = true

        let tipLabel = UILabel()
        tipLabel.text = "点击头像更换，保存后生效"
        tipLabel.font = Theme.Font.caption
        tipLabel.textColor = Theme.Color.textTertiary
        tipLabel.numberOfLines = 0

        changeAvatarButton.setTitle("更换头像", for: .normal)
        changeAvatarButton.titleLabel?.font = Theme.Font.footnote
        changeAvatarButton.setTitleColor(Theme.Color.brand, for: .normal)
        changeAvatarButton.contentHorizontalAlignment = .left
        changeAvatarButton.addTarget(self, action: #selector(showAvatarPicker), for: .touchUpInside)

        let textStack = UIStackView(arrangedSubviews: [tipLabel, changeAvatarButton])
        textStack.axis = .vertical
        textStack.spacing = 2
        textStack.alignment = .leading

        row.addArrangedSubview(avatarView)
        row.addArrangedSubview(textStack)
        contentStack.addArrangedSubview(row)
    }

    private func buildFieldSection() {
        contentStack.addArrangedSubview(makeFieldLabel("昵称"))
        configureTextField(nicknameField, placeholder: "请输入昵称", keyboard: .default)
        contentStack.addArrangedSubview(nicknameField)

        contentStack.addArrangedSubview(makeFieldLabel("个性签名"))
        signatureView.font = Theme.Font.body
        signatureView.textColor = Theme.Color.textPrimary
        signatureView.backgroundColor = Theme.Color.surface
        signatureView.layer.cornerRadius = Theme.Metric.cornerMedium
        signatureView.textContainerInset = UIEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        signatureView.delegate = self
        signatureView.translatesAutoresizingMaskIntoConstraints = false
        signatureView.heightAnchor.constraint(equalToConstant: 96).isActive = true
        contentStack.addArrangedSubview(signatureView)

        signaturePlaceholder.text = "介绍一下自己吧"
        signaturePlaceholder.font = Theme.Font.body
        signaturePlaceholder.textColor = Theme.Color.textTertiary
        signaturePlaceholder.isUserInteractionEnabled = false
        signaturePlaceholder.translatesAutoresizingMaskIntoConstraints = false
        signatureView.addSubview(signaturePlaceholder)

        NSLayoutConstraint.activate([
            signaturePlaceholder.topAnchor.constraint(equalTo: signatureView.topAnchor, constant: 10),
            signaturePlaceholder.leadingAnchor.constraint(equalTo: signatureView.leadingAnchor, constant: 14),
            signaturePlaceholder.trailingAnchor.constraint(lessThanOrEqualTo: signatureView.trailingAnchor,
                                                            constant: -14)
        ])

        signatureCounter.font = Theme.Font.caption
        signatureCounter.textColor = Theme.Color.textTertiary
        signatureCounter.textAlignment = .right
        contentStack.addArrangedSubview(signatureCounter)

        contentStack.addArrangedSubview(makeFieldLabel("身高(cm)"))
        configureTextField(heightField, placeholder: "请输入身高", keyboard: .numberPad)
        contentStack.addArrangedSubview(heightField)

        contentStack.addArrangedSubview(makeFieldLabel("体重(kg)"))
        configureTextField(weightField, placeholder: "请输入体重", keyboard: .numberPad)
        contentStack.addArrangedSubview(weightField)

        contentStack.addArrangedSubview(makeFieldLabel("擅长"))
        configureTextField(specialityField, placeholder: "请输入擅长的内容", keyboard: .default)
        contentStack.addArrangedSubview(specialityField)
    }

    private func buildEntrySection() {
        contentStack.addArrangedSubview(makeFieldLabel("标签与展示"))
        contentStack.addArrangedSubview(makeEntryButton(title: "性格标签",
                                                         detailLabel: nil,
                                                         action: #selector(openCharacterTags)))
        contentStack.addArrangedSubview(makeEntryButton(title: "兴趣标签",
                                                         detailLabel: interestDetailLabel,
                                                         action: #selector(openInterestTags)))
        contentStack.addArrangedSubview(makeEntryButton(title: "喜欢的声音",
                                                         detailLabel: nil,
                                                         action: #selector(openFavoriteSoundTags)))
        contentStack.addArrangedSubview(makeEntryButton(title: "语音介绍",
                                                         detailLabel: voiceDetailLabel,
                                                         action: #selector(openVoiceIntro)))
        contentStack.addArrangedSubview(makeEntryButton(title: "我的相册",
                                                         detailLabel: albumDetailLabel,
                                                         action: #selector(openAlbum)))
        contentStack.addArrangedSubview(makeEntryButton(title: "生日",
                                                         detailLabel: birthdayDetailLabel,
                                                         action: #selector(openBirthday)))
        contentStack.addArrangedSubview(makeEntryButton(title: "地区",
                                                         detailLabel: regionDetailLabel,
                                                         action: #selector(openRegion)))
    }

    // MARK: - 生日 / 地区

    @objc private func openBirthday() {
        let controller = BirthdayPickerViewController(initialBirthday: info?.birthday) { [weak self] value in
            guard let self else { return }
            Task {
                do {
                    try await ProfileExtrasService.saveBirthday(value)
                    await MainActor.run {
                        self.birthdayDetailLabel.text = value
                        self.showToast("生日已保存")
                    }
                    await self.load()
                } catch {
                    await MainActor.run { self.showError(error) }
                }
            }
        }
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openRegion() {
        let current = ProfileRegionCatalog.shared.selection(
            provinceName: info?.provinceName,
            cityName: info?.cityName,
            countyName: info?.countyName
        )
        let controller = RegionPickerViewController(selection: current) { [weak self] selection in
            guard let self else { return }
            Task {
                do {
                    try await ProfileExtrasService.saveRegion(selection)
                    await MainActor.run {
                        self.regionDetailLabel.text = selection.displayText
                        self.showToast("地区已保存")
                    }
                    await self.load()
                } catch {
                    await MainActor.run { self.showError(error) }
                }
            }
        }
        navigationController?.pushViewController(controller, animated: true)
    }

    private func buildSaveButton() {
        saveButton.setTitle("保存", for: .normal)
        saveButton.titleLabel?.font = Theme.Font.title
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.backgroundColor = Theme.Color.brand
        saveButton.layer.cornerRadius = 24
        saveButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        contentStack.addArrangedSubview(saveButton)
    }

    private func makeFieldLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        return label
    }

    private func configureTextField(_ field: UITextField,
                                    placeholder: String,
                                    keyboard: UIKeyboardType) {
        field.placeholder = placeholder
        field.keyboardType = keyboard
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.autocorrectionType = .no
        field.delegate = self
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    private func makeEntryButton(title: String,
                                 detailLabel: UILabel?,
                                 action: Selector) -> UIButton {
        let button = UIButton(type: .custom)
        button.backgroundColor = Theme.Color.surface
        button.layer.cornerRadius = Theme.Metric.cornerMedium
        button.heightAnchor.constraint(equalToConstant: 52).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)

        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(titleLabel)

        let chevron = UIImageView(image: UIImage(systemName: "chevron.right"))
        chevron.tintColor = Theme.Color.textTertiary
        chevron.translatesAutoresizingMaskIntoConstraints = false
        button.addSubview(chevron)

        if let detailLabel {
            detailLabel.font = Theme.Font.footnote
            detailLabel.textColor = Theme.Color.textSecondary
            detailLabel.textAlignment = .right
            detailLabel.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview(detailLabel)
            NSLayoutConstraint.activate([
                detailLabel.trailingAnchor.constraint(equalTo: chevron.leadingAnchor, constant: -8),
                detailLabel.centerYAnchor.constraint(equalTo: button.centerYAnchor),
                detailLabel.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 10)
            ])
        }

        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 14),
            titleLabel.centerYAnchor.constraint(equalTo: button.centerYAnchor),

            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -14),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 16)
        ])

        return button
    }

    // MARK: - 加载

    private func load() async {
        guard AuthManager.shared.isLoggedIn else {
            await MainActor.run { self.showToast("请先登录") }
            return
        }
        do {
            let info = try await ProfileEditService.fetchMyInfo()
            await MainActor.run { self.apply(info) }
        } catch {
            await MainActor.run { self.showError(error) }
        }
    }

    private func apply(_ info: ProfileEditInfo) {
        self.info = info
        nicknameField.text = info.nickname
        signatureView.text = info.signature ?? ""
        heightField.text = info.stature ?? ""
        weightField.text = info.weight ?? ""
        specialityField.text = info.speciality ?? ""
        interestTagIds = info.interestTagIdList
        avatarView.setImage(url: info.avatar.flatMap(URL.init(string:)))
        signaturePlaceholder.isHidden = !(info.signature ?? "").isEmpty

        if let names = info.interestTagNames, !names.isEmpty {
            interestDetailLabel.text = names
        } else if !interestTagIds.isEmpty {
            interestDetailLabel.text = "\(interestTagIds.count)个"
        } else {
            interestDetailLabel.text = "未选择"
        }

        if let voice = info.voiceUrl, !voice.isEmpty {
            let duration = info.voiceDuration ?? 0
            voiceDetailLabel.text = duration > 0 ? "\(duration)S" : "已录制"
        } else {
            voiceDetailLabel.text = "未录制"
        }

        let albumCount = info.imageList.count
        albumDetailLabel.text = albumCount > 0 ? "\(albumCount)张" : "暂无照片"
        birthdayDetailLabel.text = (info.birthday?.isEmpty == false) ? info.birthday : "未设置"
        let regionParts = [info.provinceName, info.cityName, info.countyName]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        regionDetailLabel.text = regionParts.isEmpty ? "未设置" : regionParts.joined(separator: " ") 
        updateSignatureCounter()
    }

    private func updateSignatureCounter() {
        let count = (signatureView.text ?? "").count
        signatureCounter.text = "\(count)/\(ProfileEditValidator.signatureMax)"
        signaturePlaceholder.isHidden = !(signatureView.text ?? "").isEmpty
    }

    // MARK: - 头像

    @objc private func showAvatarPicker() {
        guard !isUploadingAvatar else { return }
        view.endEditing(true)

        let alert = UIAlertController(title: "更换头像", message: nil, preferredStyle: .actionSheet)
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            alert.addAction(UIAlertAction(title: "拍照", style: .default) { [weak self] _ in
                self?.presentImagePicker(.camera)
            })
        }
        alert.addAction(UIAlertAction(title: "从相册选择", style: .default) { [weak self] _ in
            self?.presentImagePicker(.photoLibrary)
        })
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = avatarView
            popover.sourceRect = avatarView.bounds
        }
        present(alert, animated: true)
    }

    private func presentImagePicker(_ sourceType: UIImagePickerController.SourceType) {
        let picker = UIImagePickerController()
        picker.sourceType = sourceType
        picker.allowsEditing = true
        picker.delegate = self
        present(picker, animated: true)
    }

    private func uploadAvatar(_ image: UIImage) {
        guard let data = image.jpegData(compressionQuality: 0.8) else {
            showToast("图片处理失败")
            return
        }
        isUploadingAvatar = true
        changeAvatarButton.isEnabled = false
        showLoading("上传头像中")
        Task {
            do {
                let url = try await ProfileEditService.uploadImage(data)
                await MainActor.run {
                    self.hideLoading()
                    self.isUploadingAvatar = false
                    self.changeAvatarButton.isEnabled = true
                    self.selectedAvatarURL = url
                    self.avatarView.image = image
                    self.showToast("头像已上传，保存后生效")
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.isUploadingAvatar = false
                    self.changeAvatarButton.isEnabled = true
                    self.showError(error)
                }
            }
        }
    }

    // MARK: - 入口

    @objc private func openCharacterTags() {
        let controller = CharacterLabelViewController(kind: .character, selectedIds: [])
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openInterestTags() {
        let controller = CharacterLabelViewController(
            kind: .interest,
            selectedIds: interestTagIds
        ) { [weak self] ids in
            self?.interestTagIds = ids
            self?.interestDetailLabel.text = ids.isEmpty ? "未选择" : "\(ids.count)个"
        }
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openFavoriteSoundTags() {
        let controller = CharacterLabelViewController(kind: .favoriteSound, selectedIds: [])
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openVoiceIntro() {
        let controller = VoiceIntroViewController(
            voiceUrl: info?.voiceUrl,
            voiceDuration: info?.voiceDuration
        ) { [weak self] url, duration in
            if let url, !url.isEmpty {
                let seconds = duration ?? 0
                self?.voiceDetailLabel.text = seconds > 0 ? "\(seconds)S" : "已录制"
            } else {
                self?.voiceDetailLabel.text = "未录制"
            }
        }
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openAlbum() {
        let userId = AuthManager.shared.currentUser?.id ?? ""
        let controller = PhotoAlbumViewController(userId: userId, isEditable: true)
        navigationController?.pushViewController(controller, animated: true)
    }

    // MARK: - 保存

    @objc private func saveTapped() {
        guard !isSaving else { return }
        view.endEditing(true)

        let nickname = (nicknameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let error = ProfileEditValidator.nicknameError(nickname) {
            showToast(error.message)
            return
        }

        let signature = (signatureView.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !signature.isEmpty, signature.count > ProfileEditValidator.signatureMax {
            showToast("签名最多60个字符")
            return
        }

        let params = ProfileEditInfo.saveParameters(
            nickname: nickname,
            avatar: selectedAvatarURL,
            signature: signature,
            stature: (heightField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            weight: (weightField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            speciality: (specialityField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            interestTagIds: interestTagIds
        )
        guard !params.isEmpty else {
            showToast("没有需要保存的内容")
            return
        }

        isSaving = true
        saveButton.isEnabled = false
        showLoading("保存中")
        Task {
            do {
                try await ProfileEditService.saveInfo(params)
                await MainActor.run {
                    self.hideLoading()
                    self.isSaving = false
                    self.saveButton.isEnabled = true
                    self.showToast("保存成功")
                    self.goBack()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.isSaving = false
                    self.saveButton.isEnabled = true
                    self.showError(error)
                }
            }
        }
    }

    private func goBack() {
        if let navigationController, navigationController.viewControllers.count > 1 {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}

// MARK: - 文本输入

extension ProfileEditViewController: UITextFieldDelegate, UITextViewDelegate {

    func textField(_ textField: UITextField,
                   shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        let current = textField.text ?? ""
        guard let swiftRange = Range(range, in: current) else { return true }
        let next = current.replacingCharacters(in: swiftRange, with: string)

        if textField === nicknameField {
            return next.count <= ProfileEditValidator.nicknameMax
        }
        if textField === heightField || textField === weightField {
            return next.count <= 3
        }
        if textField === specialityField {
            return next.count <= 10
        }
        return true
    }

    func textView(_ textView: UITextView,
                  shouldChangeTextIn range: NSRange,
                  replacementText text: String) -> Bool {
        let current = textView.text ?? ""
        guard let swiftRange = Range(range, in: current) else { return true }
        let next = current.replacingCharacters(in: swiftRange, with: text)
        return next.count <= ProfileEditValidator.signatureMax
    }

    func textViewDidChange(_ textView: UITextView) {
        updateSignatureCounter()
    }
}

// MARK: - 选图

extension ProfileEditViewController: UIImagePickerControllerDelegate, UINavigationControllerDelegate {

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
