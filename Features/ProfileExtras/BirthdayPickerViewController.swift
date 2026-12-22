import UIKit

/// 生日选择页。
///
/// 只负责选日期 + 回调 `yyyy-MM-dd` 字符串,不直接发请求,方便从
/// `ProfileEditViewController` 里任何位置复用。真实保存走
/// `ProfileExtrasService.saveBirthday(_:)`(后端 `saveUserInfo` 的 `birthday` 字段)。
final class BirthdayPickerViewController: BaseViewController {

    private let titleLabel = UILabel()
    private let datePicker = UIDatePicker()
    private let previewLabel = UILabel()
    private let saveButton = UIButton(type: .system)

    private let onSave: (String) -> Void
    private let initialBirthday: String?

    /// - Parameters:
    ///   - initialBirthday: 当前已保存的生日,`yyyy-MM-dd`;为空或超出范围则默认选中最大可选日期。
    ///   - onSave: 点击保存后回调 `yyyy-MM-dd`。页面随后会返回上一页。
    init(initialBirthday: String?, onSave: @escaping (String) -> Void) {
        self.initialBirthday = initialBirthday
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "选择生日"
        setupUI()
        configureDate()
    }

    private func setupUI() {
        titleLabel.text = "出生日期"
        titleLabel.font = Theme.Font.body
        titleLabel.textColor = Theme.Color.textPrimary
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(titleLabel)

        datePicker.datePickerMode = .date
        datePicker.preferredDatePickerStyle = .wheels
        datePicker.locale = Locale(identifier: "zh_CN")
        datePicker.calendar = Calendar(identifier: .gregorian)
        datePicker.timeZone = TimeZone.current
        datePicker.addTarget(self, action: #selector(dateChanged), for: .valueChanged)
        datePicker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(datePicker)

        previewLabel.font = Theme.Font.footnote
        previewLabel.textColor = Theme.Color.textSecondary
        previewLabel.textAlignment = .center
        previewLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(previewLabel)

        saveButton.setTitle("保存", for: .normal)
        saveButton.setTitleColor(.white, for: .normal)
        saveButton.titleLabel?.font = Theme.Font.title
        saveButton.backgroundColor = Theme.Color.brand
        saveButton.layer.cornerRadius = Theme.Metric.cornerMedium
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)
        saveButton.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(saveButton)

        NSLayoutConstraint.activate([
            titleLabel.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            titleLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),

            datePicker.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),
            datePicker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            datePicker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            previewLabel.topAnchor.constraint(equalTo: datePicker.bottomAnchor, constant: 8),
            previewLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            previewLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            saveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            saveButton.heightAnchor.constraint(equalToConstant: 48)
        ])
    }

    private func configureDate() {
        let range = ProfileExtraDate.birthdayRange(now: Date())
        datePicker.minimumDate = range.minimum
        datePicker.maximumDate = range.maximum
        if let existing = ProfileExtraDate.date(from: initialBirthday),
           existing >= range.minimum, existing <= range.maximum {
            datePicker.date = existing
        } else {
            datePicker.date = range.maximum
        }
        updatePreview()
    }

    @objc private func dateChanged() {
        updatePreview()
    }

    private func updatePreview() {
        previewLabel.text = "已选择：\(ProfileExtraDate.string(from: datePicker.date))"
    }

    @objc private func saveTapped() {
        let date = datePicker.date
        let range = ProfileExtraDate.birthdayRange(now: Date())
        guard date >= range.minimum, date <= range.maximum else {
            showToast("生日需在 18-65 岁之间")
            return
        }
        onSave(ProfileExtraDate.string(from: date))
        if let navigationController {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}
