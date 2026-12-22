import UIKit

/// 省 / 市 / 区三级选择页。
///
/// 数据来自本地 `ChinaRegionData`,不请求后端、不调用定位。选择完成后回调
/// `ProfileRegionSelection`,由调用方写回 `saveUserInfo` 的
/// `provinceName / cityName / countyName`(可使用
/// `ProfileExtrasService.saveRegion(_:)` 自动保留详细地址/经纬度)。
final class RegionPickerViewController: BaseViewController {

    private let catalog = ProfileRegionCatalog.shared
    private let picker = UIPickerView()
    private let previewLabel = UILabel()
    private let saveButton = UIButton(type: .system)

    private let initialSelection: ProfileRegionSelection?
    private let onSave: (ProfileRegionSelection) -> Void

    private var selectedProvince = 0
    private var selectedCity = 0
    private var selectedCounty = 0

    init(selection: ProfileRegionSelection?,
         onSave: @escaping (ProfileRegionSelection) -> Void) {
        self.initialSelection = selection
        self.onSave = onSave
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationItem.title = "选择地区"
        setupUI()
        applyInitialSelection()
    }

    private func setupUI() {
        picker.dataSource = self
        picker.delegate = self
        picker.locale = Locale(identifier: "zh_CN")
        picker.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(picker)

        previewLabel.font = Theme.Font.footnote
        previewLabel.textColor = Theme.Color.textSecondary
        previewLabel.textAlignment = .center
        previewLabel.numberOfLines = 0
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
            picker.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 20),
            picker.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            picker.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            picker.heightAnchor.constraint(equalToConstant: 216),

            previewLabel.topAnchor.constraint(equalTo: picker.bottomAnchor, constant: 12),
            previewLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            previewLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            saveButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            saveButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            saveButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -20),
            saveButton.heightAnchor.constraint(equalToConstant: 48)
        ])
    }

    // MARK: - 当前选择

    private var currentProvince: ProfileRegionProvince? {
        guard catalog.provinces.indices.contains(selectedProvince) else { return nil }
        return catalog.provinces[selectedProvince]
    }

    private var currentCities: [ProfileRegionCity] {
        currentProvince?.cities ?? []
    }

    private var currentCity: ProfileRegionCity? {
        guard currentCities.indices.contains(selectedCity) else { return nil }
        return currentCities[selectedCity]
    }

    private var currentCounties: [String] {
        currentCity?.districts ?? []
    }

    private var currentSelection: ProfileRegionSelection? {
        guard let province = currentProvince, let city = currentCity else { return nil }
        let county = currentCounties.indices.contains(selectedCounty)
            ? currentCounties[selectedCounty]
            : (currentCounties.first ?? "")
        return ProfileRegionSelection(
            provinceName: province.name,
            cityName: city.name,
            countyName: county
        )
    }

    private func applyInitialSelection() {
        guard let initialSelection,
              let matched = catalog.selection(
                provinceName: initialSelection.provinceName,
                cityName: initialSelection.cityName,
                countyName: initialSelection.countyName
              ),
              let provinceIndex = catalog.provinces.firstIndex(where: { $0.name == matched.provinceName })
        else {
            picker.reloadAllComponents()
            updatePreview()
            return
        }

        selectedProvince = provinceIndex
        if let cityIndex = currentCities.firstIndex(where: { $0.name == matched.cityName }) {
            selectedCity = cityIndex
        } else {
            selectedCity = 0
        }
        if let countyIndex = currentCounties.firstIndex(of: matched.countyName) {
            selectedCounty = countyIndex
        } else {
            selectedCounty = 0
        }

        picker.reloadAllComponents()
        picker.selectRow(selectedProvince, inComponent: 0, animated: false)
        picker.selectRow(selectedCity, inComponent: 1, animated: false)
        picker.selectRow(selectedCounty, inComponent: 2, animated: false)
        updatePreview()
    }

    private func updatePreview() {
        guard let selection = currentSelection else {
            previewLabel.text = "暂无可选地区"
            saveButton.isEnabled = false
            saveButton.alpha = 0.5
            return
        }
        previewLabel.text = "已选择：\(selection.displayText)"
        saveButton.isEnabled = true
        saveButton.alpha = 1
    }

    @objc private func saveTapped() {
        guard let selection = currentSelection else {
            showToast("请选择地区")
            return
        }
        onSave(selection)
        if let navigationController {
            navigationController.popViewController(animated: true)
        } else {
            dismiss(animated: true)
        }
    }
}

// MARK: - Picker

extension RegionPickerViewController: UIPickerViewDataSource, UIPickerViewDelegate {

    func numberOfComponents(in pickerView: UIPickerView) -> Int {
        3
    }

    func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
        switch component {
        case 0: return catalog.provinces.count
        case 1: return currentCities.count
        default: return currentCounties.count
        }
    }

    func pickerView(_ pickerView: UIPickerView, titleForRow row: Int, forComponent component: Int) -> String? {
        switch component {
        case 0:
            return catalog.provinces.indices.contains(row) ? catalog.provinces[row].name : nil
        case 1:
            return currentCities.indices.contains(row) ? currentCities[row].name : nil
        default:
            return currentCounties.indices.contains(row) ? currentCounties[row] : nil
        }
    }

    func pickerView(_ pickerView: UIPickerView, didSelectRow row: Int, inComponent component: Int) {
        switch component {
        case 0:
            selectedProvince = row
            selectedCity = 0
            selectedCounty = 0
            pickerView.reloadAllComponents()
            pickerView.selectRow(selectedProvince, inComponent: 0, animated: false)
            pickerView.selectRow(0, inComponent: 1, animated: false)
            pickerView.selectRow(0, inComponent: 2, animated: false)
        case 1:
            selectedCity = row
            selectedCounty = 0
            pickerView.reloadComponent(2)
            pickerView.selectRow(0, inComponent: 2, animated: false)
        default:
            selectedCounty = row
        }
        updatePreview()
    }

    func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat {
        max((view.bounds.width - 32) / 3, 80)
    }
}
