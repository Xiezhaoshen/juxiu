import UIKit
import PhotosUI

/// 语聊房设置(安卓 `ManagerRoomActivity` 的标题/公告/密码/礼物值开关)。
final class RoomSettingsViewController: BaseViewController {

    private let roomId: String
    private let current: JSONObject

    private let titleField = UITextField()
    private let announcementField = UITextField()
    private let passwordField = UITextField()
    private let introductionField = UITextField()
    private let showGiftNumSwitch = UISwitch()
    private let automaticSwitch = UISwitch()
    private let saveButton = UIButton(type: .system)
    private let coverView = UIImageView()
    private let coverButton = UIButton(type: .system)

    private var coverRemoteURL: String?
    private var coverData: Data?
    private var isSaving = false

    init(roomId: String, current: JSONObject) {
        self.roomId = roomId
        self.current = current
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "房间设置"
        setupUI()
        fill()
    }

    private func setupUI() {
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        configure(titleField, placeholder: "房间标题")
        configure(announcementField, placeholder: "房间公告")
        configure(passwordField, placeholder: "房间密码（留空清除）")
        configure(introductionField, placeholder: "房间简介")

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = Theme.Metric.cornerLarge
        coverView.backgroundColor = Theme.Color.surface
        coverView.image = UIImage(systemName: "photo")
        coverView.tintColor = Theme.Color.textTertiary
        coverView.translatesAutoresizingMaskIntoConstraints = false
        coverView.heightAnchor.constraint(equalToConstant: 150).isActive = true
        stack.addArrangedSubview(coverView)

        coverButton.setTitle("更换房间封面", for: .normal)
        coverButton.titleLabel?.font = Theme.Font.footnote
        coverButton.setTitleColor(Theme.Color.brand, for: .normal)
        coverButton.addTarget(self, action: #selector(coverTapped), for: .touchUpInside)
        stack.addArrangedSubview(coverButton)

        stack.addArrangedSubview(makeLabel("标题"))
        stack.addArrangedSubview(titleField)
        stack.addArrangedSubview(makeLabel("公告"))
        stack.addArrangedSubview(announcementField)
        stack.addArrangedSubview(makeLabel("房间密码"))
        stack.addArrangedSubview(passwordField)
        stack.addArrangedSubview(makeLabel("简介"))
        stack.addArrangedSubview(introductionField)

        stack.addArrangedSubview(makeSwitchRow(title: "显示礼物值", toggle: showGiftNumSwitch))
        stack.addArrangedSubview(makeSwitchRow(title: "自动上麦", toggle: automaticSwitch))

        saveButton.setTitle("保存设置", for: .normal)
        saveButton.titleLabel?.font = Theme.Font.bodyMedium
        saveButton.setTitleColor(Theme.Color.androidBgTop, for: .normal)
        saveButton.backgroundColor = Theme.Color.androidAccent
        saveButton.layer.cornerRadius = 22
        saveButton.heightAnchor.constraint(equalToConstant: 44).isActive = true
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        stack.addArrangedSubview(saveButton)

        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.frameLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -16)
        ])

        for field in [titleField, announcementField, passwordField, introductionField] {
            field.heightAnchor.constraint(equalToConstant: 44).isActive = true
        }
    }

    private func fill() {
        if let image = current.string("image", "cover"), !image.isEmpty {
            coverRemoteURL = image
            coverView.setImage(url: URL(string: image))
        }
        titleField.text = current.string("title")
        announcementField.text = current.string("announcement")
        passwordField.text = current.string("directPassword")
        introductionField.text = current.string("introduction")
        showGiftNumSwitch.isOn = (current.int("showGiftNum") ?? 1) == 1
        automaticSwitch.isOn = (current.int("automatic") ?? 0) == 1
    }

    private func configure(_ field: UITextField, placeholder: String) {
        field.font = Theme.Font.body
        field.textColor = Theme.Color.textPrimary
        field.backgroundColor = Theme.Color.surface
        field.layer.cornerRadius = Theme.Metric.cornerMedium
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 1))
        field.leftViewMode = .always
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder,
            attributes: [.foregroundColor: Theme.Color.textTertiary]
        )
    }

    private func makeLabel(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = Theme.Font.caption
        label.textColor = Theme.Color.textTertiary
        return label
    }

    private func makeSwitchRow(title: String, toggle: UISwitch) -> UIView {
        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .center
        let label = UILabel()
        label.text = title
        label.font = Theme.Font.body
        label.textColor = Theme.Color.textPrimary
        row.addArrangedSubview(label)
        row.addArrangedSubview(UIView())
        row.addArrangedSubview(toggle)
        return row
    }

    @objc private func coverTapped() {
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
        isSaving = true
        saveButton.isEnabled = false
        showLoading("保存中")

        let password = passwordField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var params: [String: String] = [
            "title": titleField.text ?? "",
            "announcement": announcementField.text ?? "",
            "introduction": introductionField.text ?? "",
            "directPassword": password.isEmpty ? "-1" : password,
            "showGiftNum": showGiftNumSwitch.isOn ? "1" : "0",
            "automatic": automaticSwitch.isOn ? "1" : "0"
        ]

        Task {
            do {
                if let data = coverData {
                    let url = try await Uploader.uploadImage(data, fileName: "room_cover.jpg")
                    params["image"] = url
                    coverData = nil
                } else if let coverRemoteURL {
                    params["image"] = coverRemoteURL
                }
                try await RoomManageService.updateSettings(roomId: roomId, params: params)
                await MainActor.run {
                    self.isSaving = false
                    self.saveButton.isEnabled = true
                    self.hideLoading()
                    self.showToast("设置已保存")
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

extension RoomSettingsViewController: PHPickerViewControllerDelegate {

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider,
              provider.canLoadObject(ofClass: UIImage.self) else { return }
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
                self.coverData = data
                self.coverRemoteURL = nil
                self.coverView.image = image
            }
        }
    }
}
