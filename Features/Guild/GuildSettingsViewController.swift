import UIKit
import PhotosUI

/// 公会设置：简介、头像、是否允许申请加入。
/// 接口:`union/union/setIntro`、`setAvatar`、`setIsJoin`。
final class GuildSettingsViewController: BaseViewController {

    private let unionId: String
    private let avatarView = UIImageView()
    private let avatarButton = UIButton(type: .system)
    private let introView = UITextView()
    private let introPlaceholder = UILabel()
    private let joinSwitch = UISwitch()
    private let saveButton = UIButton(type: .system)

    private var avatarRemoteURL: String?
    private var avatarData: Data?
    private var originalIntro = ""
    private var originalAvatar: String?
    private var originalJoinAllowed = true
    private var isLoading = false
    private var isSaving = false

    init(unionId: String) {
        self.unionId = unionId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "公会设置"
        setupUI()
        Task { await load() }
    }

    private func setupUI() {
        let scroll = UIScrollView()
        scroll.keyboardDismissMode = .onDrag
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -20)
        ])

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 40
        avatarView.backgroundColor = Theme.Color.surface
        avatarView.image = UIImage(systemName: "building.2")
        avatarView.tintColor = Theme.Color.textTertiary
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        avatarView.widthAnchor.constraint(equalToConstant: 80).isActive = true
        avatarView.heightAnchor.constraint(equalToConstant: 80).isActive = true

        avatarButton.setTitle("更换公会头像", for: .normal)
        avatarButton.titleLabel?.font = Theme.Font.footnote
        avatarButton.setTitleColor(Theme.Color.brand, for: .normal)
        avatarButton.addTarget(self, action: #selector(avatarTapped), for: .touchUpInside)

        let avatarStack = UIStackView(arrangedSubviews: [avatarView, avatarButton])
        avatarStack.axis = .vertical
        avatarStack.alignment = .center
        avatarStack.spacing = 8
        stack.addArrangedSubview(avatarStack)

        stack.addArrangedSubview(sectionLabel("公会简介"))
        introView.font = Theme.Font.body
        introView.textColor = Theme.Color.textPrimary
        introView.backgroundColor = Theme.Color.surface
        introView.layer.cornerRadius = Theme.Metric.cornerMedium
        introView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        introView.heightAnchor.constraint(equalToConstant: 120).isActive = true
        introView.delegate = self
        introView.addSubview(introPlaceholder)
        introPlaceholder.text = "填写公会简介（最多 200 字）"
        introPlaceholder.font = Theme.Font.body
        introPlaceholder.textColor = Theme.Color.textTertiary
        introPlaceholder.isUserInteractionEnabled = false
        introPlaceholder.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            introPlaceholder.topAnchor.constraint(equalTo: introView.topAnchor, constant: 10),
            introPlaceholder.leadingAnchor.constraint(equalTo: introView.leadingAnchor, constant: 13)
        ])
        stack.addArrangedSubview(introView)

        let switchRow = UIStackView()
        switchRow.axis = .horizontal
        switchRow.alignment = .center
        let switchLabel = UILabel()
        switchLabel.text = "允许申请加入公会"
        switchLabel.font = Theme.Font.body
        switchLabel.textColor = Theme.Color.textPrimary
        let spacer = UIView()
        switchRow.addArrangedSubview(switchLabel)
        switchRow.addArrangedSubview(spacer)
        switchRow.addArrangedSubview(joinSwitch)
        joinSwitch.onTintColor = Theme.Color.brand
        stack.addArrangedSubview(switchRow)

        saveButton.setTitle("保存设置", for: .normal)
        saveButton.titleLabel?.font = Theme.Font.title
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.backgroundColor = Theme.Color.brand
        saveButton.layer.cornerRadius = 24
        saveButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        stack.addArrangedSubview(saveButton)
    }

    private func sectionLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textSecondary
        return label
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        do {
            let guild = try await GuildService.fetchDetail(id: unionId)
            await MainActor.run {
                self.isLoading = false
                guard let guild else {
                    self.showToast("公会信息不存在")
                    return
                }
                self.originalIntro = guild.intro ?? ""
                self.introView.text = self.originalIntro
                self.originalJoinAllowed = guild.isJoinAllowed
                self.joinSwitch.isOn = guild.isJoinAllowed
                self.originalAvatar = guild.avatar
                if let avatar = guild.avatar, !avatar.isEmpty {
                    self.avatarRemoteURL = avatar
                    self.avatarView.setImage(url: URL(string: avatar))
                }
                self.updatePlaceholder()
            }
        } catch {
            await MainActor.run {
                self.isLoading = false
                self.showError(error)
            }
        }
    }

    private func updatePlaceholder() {
        introPlaceholder.isHidden = !introView.text.isEmpty
    }

    @objc private func avatarTapped() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func saveTapped() {
        guard !isSaving else { return }
        view.endEditing(true)
        let intro = introView.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if intro.count > 200 {
            showToast("公会简介最多 200 字")
            return
        }
        isSaving = true
        saveButton.isEnabled = false
        showLoading("保存中")
        Task {
            do {
                var avatarURL = avatarRemoteURL ?? ""
                if let data = avatarData {
                    avatarURL = try await Uploader.uploadImage(data,
                                                              fileName: "guild_avatar.jpg")
                    avatarData = nil
                }
                if avatarURL != (originalAvatar ?? "") && !avatarURL.isEmpty {
                    try await GuildService.setAvatar(unionId: unionId, avatar: avatarURL)
                }
                if intro != originalIntro {
                    try await GuildService.setIntro(unionId: unionId, intro: intro)
                }
                if joinSwitch.isOn != originalJoinAllowed {
                    try await GuildService.setJoinAllowed(unionId: unionId,
                                                          allowed: joinSwitch.isOn)
                }
                await MainActor.run {
                    self.isSaving = false
                    self.saveButton.isEnabled = true
                    self.hideLoading()
                    self.showToast("设置已保存")
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                await MainActor.run {
                    self.isSaving = false
                    self.saveButton.isEnabled = true
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }
}

extension GuildSettingsViewController: UITextViewDelegate {

    func textViewDidChange(_ textView: UITextView) {
        updatePlaceholder()
    }
}

extension GuildSettingsViewController: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else {
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async {
                    self.showToast("读取图片失败：\(error.localizedDescription)")
                }
                return
            }
            guard let image = object as? UIImage,
                  let data = image.jpegData(compressionQuality: 0.85) else {
                DispatchQueue.main.async { self.showToast("图片处理失败") }
                return
            }
            DispatchQueue.main.async {
                self.avatarData = data
                self.avatarRemoteURL = nil
                self.avatarView.image = image
            }
        }
    }
}
