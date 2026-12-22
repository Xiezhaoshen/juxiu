import UIKit
import PhotosUI

/// 注册后资料完善(对应 Android `ChooseSexActivity` → `ImproveInfoActivity` → `SelectHeaderActivity`)。
///
/// 把安卓的三步合并成一页:性别、昵称、生日、签名、头像。
/// 保存走 `user/userExtend/saveUserInfo`。
final class ProfileSetupViewController: BaseViewController {

    private let avatarView = UIImageView()
    private let avatarButton = UIButton(type: .system)
    private let nicknameField = UITextField()
    private let sexControl = UISegmentedControl(items: ["男", "女"])
    private let birthdayButton = UIButton(type: .system)
    private let signatureField = UITextField()
    private let saveButton = UIButton(type: .system)

    private var avatarRemoteURL: String?
    private var avatarData: Data?
    private var birthday: String = ""
    private var isSaving = false

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "完善资料"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "跳过",
            style: .plain,
            target: self,
            action: #selector(skipTapped)
        )
        setupUI()
        prefill()
        Task { await loadProfile() }
    }

    private func setupUI() {
        let scrollView = UIScrollView()
        scrollView.keyboardDismissMode = .onDrag
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),

            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor, constant: -24)
        ])

        avatarView.contentMode = .scaleAspectFill
        avatarView.clipsToBounds = true
        avatarView.layer.cornerRadius = 42
        avatarView.backgroundColor = Theme.Color.surface
        avatarView.image = UIImage(systemName: "person.crop.circle")
        avatarView.tintColor = Theme.Color.textTertiary
        avatarView.translatesAutoresizingMaskIntoConstraints = false
        avatarView.widthAnchor.constraint(equalToConstant: 84).isActive = true
        avatarView.heightAnchor.constraint(equalToConstant: 84).isActive = true

        avatarButton.setTitle("选择头像", for: .normal)
        avatarButton.titleLabel?.font = Theme.Font.footnote
        avatarButton.setTitleColor(Theme.Color.brand, for: .normal)
        avatarButton.addTarget(self, action: #selector(avatarTapped), for: .touchUpInside)

        let avatarStack = UIStackView(arrangedSubviews: [avatarView, avatarButton])
        avatarStack.axis = .vertical
        avatarStack.alignment = .center
        avatarStack.spacing = 8
        stack.addArrangedSubview(avatarStack)

        configure(nicknameField, placeholder: "昵称")
        stack.addArrangedSubview(label("性别"))
        sexControl.selectedSegmentTintColor = Theme.Color.brand
        sexControl.setTitleTextAttributes([.foregroundColor: UIColor.white], for: .selected)
        sexControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textSecondary], for: .normal)
        sexControl.selectedSegmentIndex = UISegmentedControl.noSegment
        sexControl.heightAnchor.constraint(equalToConstant: 36).isActive = true
        stack.addArrangedSubview(sexControl)
        stack.addArrangedSubview(nicknameField)

        stack.addArrangedSubview(label("出生日期"))
        birthdayButton.setTitle("选择出生日期", for: .normal)
        birthdayButton.setTitleColor(Theme.Color.textPrimary, for: .normal)
        birthdayButton.titleLabel?.font = Theme.Font.body
        birthdayButton.contentHorizontalAlignment = .leading
        birthdayButton.backgroundColor = Theme.Color.surface
        birthdayButton.layer.cornerRadius = Theme.Metric.cornerMedium
        birthdayButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        birthdayButton.addTarget(self, action: #selector(birthdayTapped), for: .touchUpInside)
        stack.addArrangedSubview(birthdayButton)

        configure(signatureField, placeholder: "个性签名（可选）")
        stack.addArrangedSubview(signatureField)

        saveButton.setTitle("保存并进入", for: .normal)
        saveButton.titleLabel?.font = Theme.Font.title
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.backgroundColor = Theme.Color.brand
        saveButton.layer.cornerRadius = 24
        saveButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        stack.addArrangedSubview(saveButton)
    }

    private func label(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.footnote
        label.textColor = Theme.Color.textSecondary
        return label
    }

    private func configure(_ field: UITextField, placeholder: String) {
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 14, height: 1))
        field.leftViewMode = .always
        field.heightAnchor.constraint(equalToConstant: 48).isActive = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    private func prefill() {
        guard let user = AuthManager.shared.currentUser else { return }
        nicknameField.text = user.nickname
        if let sex = user.sex, sex == 1 || sex == 2 {
            sexControl.selectedSegmentIndex = sex == 2 ? 1 : 0
        }
        if let image = user.image, let url = URL(string: image) {
            avatarView.setImage(url: url)
            avatarRemoteURL = image
        }
    }

    private func loadProfile() async {
        do {
            let info = try await ProfileEditService.fetchMyInfo()
            await MainActor.run {
                if (self.nicknameField.text ?? "").isEmpty, !info.nickname.isEmpty {
                    self.nicknameField.text = info.nickname
                }
                if let sex = info.sex, sex == 1 || sex == 2 {
                    self.sexControl.selectedSegmentIndex = sex == 2 ? 1 : 0
                }
                if let birthday = info.birthday, !birthday.isEmpty {
                    self.birthday = birthday
                    self.birthdayButton.setTitle(birthday, for: .normal)
                }
                if (self.signatureField.text ?? "").isEmpty {
                    self.signatureField.text = info.signature
                }
                if self.avatarRemoteURL == nil, let avatar = info.avatar, !avatar.isEmpty {
                    self.avatarRemoteURL = avatar
                    self.avatarView.setImage(url: URL(string: avatar))
                }
            }
        } catch {
            Log.warn("注册资料预填失败:\(error.localizedDescription)")
        }
    }

    @objc private func avatarTapped() {
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        configuration.selectionLimit = 1
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        present(picker, animated: true)
    }

    @objc private func birthdayTapped() {
        navigationController?.pushViewController(
            BirthdayPickerViewController(initialBirthday: birthday.isEmpty ? nil : birthday) { [weak self] value in
                self?.birthday = value
                self?.birthdayButton.setTitle(value, for: .normal)
            },
            animated: true
        )
    }

    @objc private func skipTapped() {
        finish()
    }

    @objc private func saveTapped() {
        guard !isSaving else { return }
        view.endEditing(true)
        let nickname = (nicknameField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !nickname.isEmpty else {
            showToast("请输入昵称")
            return
        }
        if let error = ProfileEditValidator.nicknameError(nickname) {
            showToast(error.message)
            return
        }
        save(nickname: nickname)
    }

    private func save(nickname: String) {
        guard sexControl.selectedSegmentIndex >= 0 else {
            showToast("请选择性别")
            return
        }
        guard !birthday.isEmpty else {
            showToast("请选择出生日期")
            return
        }
        isSaving = true
        saveButton.isEnabled = false
        showLoading("保存中")
        Task {
            do {
                var avatarURL = avatarRemoteURL
                if let data = avatarData {
                    avatarURL = try await Uploader.uploadImage(data, fileName: "avatar_setup.jpg")
                    avatarData = nil
                }
                var params: [String: String] = [
                    "nickname": nickname,
                    "sex": "\(sexControl.selectedSegmentIndex == 1 ? 2 : 1)",
                    "birthday": birthday
                ]
                let signature = (signatureField.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !signature.isEmpty { params["signature"] = signature }
                if let avatarURL { params["avatar"] = avatarURL }
                try await ProfileEditService.saveInfo(params)
                await MainActor.run {
                    self.isSaving = false
                    self.saveButton.isEnabled = true
                    self.hideLoading()
                    self.showToast("资料已保存")
                    self.finish()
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

    private func finish() {
        if presentingViewController != nil {
            dismiss(animated: true)
        } else if let navigationController {
            navigationController.popToRootViewController(animated: true)
        }
    }
}

extension ProfileSetupViewController: PHPickerViewControllerDelegate {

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
