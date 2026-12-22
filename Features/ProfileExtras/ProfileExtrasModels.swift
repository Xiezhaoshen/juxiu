import Foundation

extension API {
    /// 资料编辑剩余项:生日 / 地区。
    ///
    /// 后端 `RestUserExtendController.saveUserInfo(@Validated UserDTO dto)`
    /// 的 `UserDTO` 已包含 `birthday`、`provinceName`、`cityName`、`countyName`。
    /// 后端没有独立的省市区字典接口,所以地区数据由本地目录提供。
    enum ProfileExtras {
        static let saveUserInfo = "user/userExtend/saveUserInfo"
        static let myUserCenter = "user/userExtend/myUserCenter"
    }
}

/// 生日日期格式化。
///
/// 后端 `UserDTO.birthday` 是 `yyyy-MM-dd`(与 Android 传参一致),
/// 这里统一解析/格式化,避免各页面自己拼日期格式。
enum ProfileExtraDate {

    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar
    }()

    static let formatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    static func date(from text: String?) -> Date? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        // 兼容历史数据里带时分秒的写法,只取日期部分。
        let prefix = String(trimmed.prefix(10))
        return formatter.date(from: prefix)
    }

    /// Android `SelectDatePop` 的生日范围:最小为「今年 - 65」的 1 月 1 日,
    /// 最大为「18 年前的今天」。后端只拦截未来日期,本地按 Android 体验收窄。
    static func birthdayRange(now: Date = Date()) -> (minimum: Date, maximum: Date) {
        let year = calendar.component(.year, from: now)
        let minimum = calendar.date(from: DateComponents(year: year - 65, month: 1, day: 1)) ?? now
        let maximum = calendar.date(byAdding: .year, value: -18, to: now) ?? now
        return (minimum, maximum)
    }
}

// MARK: - 地区

struct ProfileRegionSelection: Equatable {
    let provinceName: String
    let cityName: String
    let countyName: String

    init(provinceName: String, cityName: String, countyName: String) {
        self.provinceName = provinceName
        self.cityName = cityName
        self.countyName = countyName
    }

    var displayText: String {
        var parts = [provinceName]
        if !cityName.isEmpty, cityName != provinceName { parts.append(cityName) }
        if !countyName.isEmpty { parts.append(countyName) }
        return parts.joined(separator: " ")
    }
}

struct ProfileRegionCity {
    let name: String
    let districts: [String]
}

struct ProfileRegionProvince {
    let name: String
    let cities: [ProfileRegionCity]
}

private struct ProfileRegionProvincePayload: Decodable {
    let n: String
    let c: [ProfileRegionCityPayload]
}

private struct ProfileRegionCityPayload: Decodable {
    let n: String
    let a: [String]
}

/// 本地省市区目录。
///
/// 数据来自 `ChinaRegionData`(Android 适配包里的本地字典),不联网、不用定位。
/// `selection` 支持把后端返回的旧名称(如「广东」与「广东省」)尽量匹配回目录。
struct ProfileRegionCatalog {

    static let shared = ProfileRegionCatalog()

    let provinces: [ProfileRegionProvince]

    init(json: String = ChinaRegionData.json) {
        guard let data = json.data(using: .utf8),
              let payloads = try? JSONDecoder().decode([ProfileRegionProvincePayload].self, from: data)
        else {
            provinces = []
            return
        }
        provinces = payloads.map { province in
            ProfileRegionProvince(
                name: province.n,
                cities: province.c.map { city in
                    ProfileRegionCity(name: city.n, districts: city.a)
                }
            )
        }
    }

    /// 按已有资料定位目录,用于 picker 打开时预选。
    func selection(provinceName: String?,
                   cityName: String?,
                   countyName: String?) -> ProfileRegionSelection? {
        guard let province = matchProvince(provinceName), let city = matchCity(cityName, in: province) else {
            return nil
        }
        let county = matchCounty(countyName, in: city)
        return ProfileRegionSelection(
            provinceName: province.name,
            cityName: city.name,
            countyName: county ?? ""
        )
    }

    private func matchProvince(_ name: String?) -> ProfileRegionProvince? {
        guard let name else { return provinces.first }
        if let exact = provinces.first(where: { $0.name == name }) { return exact }
        let normalized = Self.normalize(name)
        return provinces.first(where: { Self.normalize($0.name) == normalized }) ?? provinces.first
    }

    private func matchCity(_ name: String?, in province: ProfileRegionProvince) -> ProfileRegionCity? {
        guard let name else { return province.cities.first }
        if let exact = province.cities.first(where: { $0.name == name }) { return exact }
        let normalized = Self.normalize(name)
        return province.cities.first(where: { Self.normalize($0.name) == normalized })
            ?? province.cities.first
    }

    private func matchCounty(_ name: String?, in city: ProfileRegionCity) -> String? {
        guard let name else { return city.districts.first }
        if let exact = city.districts.first(where: { $0 == name }) { return exact }
        let normalized = Self.normalize(name)
        return city.districts.first(where: { Self.normalize($0) == normalized }) ?? city.districts.first
    }

    private static func normalize(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed
            .replacingOccurrences(of: "特别行政区", with: "")
            .replacingOccurrences(of: "自治区", with: "")
            .replacingOccurrences(of: "壮族", with: "")
            .replacingOccurrences(of: "回族", with: "")
            .replacingOccurrences(of: "维吾尔", with: "")
            .replacingOccurrences(of: "省", with: "")
            .replacingOccurrences(of: "市", with: "")
    }
}

// MARK: - 服务

/// 资料编辑里与地区相关的既有字段。
///
/// 后端 `saveUserInfo` 在 `provinceName` 非空时会把 `detailedAddress`、
/// `longitude`、`dimensionality` 一起按 DTO 覆盖写入;客户端如果只传省市区,
/// 这三个字段会被置空。这里先读出再原样带回,避免改地区时丢详细地址。
struct ProfileExtraLocationDetail {
    let detailedAddress: String?
    let longitude: String?
    let dimensionality: String?

    init(detailedAddress: String?, longitude: String?, dimensionality: String?) {
        self.detailedAddress = detailedAddress
        self.longitude = longitude
        self.dimensionality = dimensionality
    }

    init(center: JSONObject) {
        let extend = center.object("userExtend", "extend") ?? center
        detailedAddress = extend.string("detailedAddress", "detailed_address")
        longitude = extend.string("longitude")
        dimensionality = extend.string("dimensionality")
    }
}

enum ProfileExtrasService {

    /// 保存生日,格式 `yyyy-MM-dd`。与后端一致:未来日期直接拦截。
    static func saveBirthday(_ text: String) async throws {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        guard let date = ProfileExtraDate.date(from: value), date <= Date() else {
            throw APIError.business(code: -1, message: "生日选择有误")
        }
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.ProfileExtras.saveUserInfo,
                parameters: Endpoint.params(("birthday", ProfileExtraDate.string(from: date)))
            )
        )
    }

    /// 保存省市区,并保留后端会一并覆盖的详细地址/经纬度字段。
    static func saveRegion(_ selection: ProfileRegionSelection) async throws {
        guard !selection.provinceName.isEmpty else { return }
        let center = try await APIClient.shared.request(
            Endpoint(path: API.ProfileExtras.myUserCenter, method: .get),
            as: JSONObject.self
        )
        let detail = ProfileExtraLocationDetail(center: center)
        try await APIClient.shared.requestVoid(
            Endpoint(
                path: API.ProfileExtras.saveUserInfo,
                parameters: regionParameters(selection: selection, detail: detail)
            )
        )
    }

    /// 纯函数:构造 `saveUserInfo` 的省市区参数,便于单测确认不会丢字段。
    static func regionParameters(selection: ProfileRegionSelection,
                                 detail: ProfileExtraLocationDetail) -> [String: String] {
        var params: [String: String] = [
            "provinceName": selection.provinceName,
            "cityName": selection.cityName,
            "countyName": selection.countyName
        ]
        if let detailed = detail.detailedAddress, !detailed.isEmpty {
            params["detailedAddress"] = detailed
        }
        if let longitude = detail.longitude, !longitude.isEmpty {
            params["longitude"] = longitude
        }
        if let dimensionality = detail.dimensionality, !dimensionality.isEmpty {
            params["dimensionality"] = dimensionality
        }
        return params
    }
}
