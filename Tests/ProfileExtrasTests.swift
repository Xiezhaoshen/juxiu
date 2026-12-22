import XCTest
@testable import JuxiuLive

/// 生日 / 地区选择与保存参数测试。
final class ProfileExtrasTests: XCTestCase {

    func testEndpointPaths() {
        XCTAssertEqual(API.ProfileExtras.saveUserInfo, "user/userExtend/saveUserInfo")
        XCTAssertEqual(API.ProfileExtras.myUserCenter, "user/userExtend/myUserCenter")
    }

    func testBirthdayParseAndFormat() {
        XCTAssertEqual(ProfileExtraDate.string(from: ProfileExtraDate.date(from: "2026-12-20")!), "2026-12-20")
        XCTAssertNotNil(ProfileExtraDate.date(from: "2026-12-20 11:30:00"),
                        "历史数据带时分秒时只取日期部分")
        XCTAssertNil(ProfileExtraDate.date(from: ""))
        XCTAssertNil(ProfileExtraDate.date(from: "不是日期"))
    }

    func testBirthdayRangeMatchesAndroidSelectDatePop() {
        let now = ProfileExtraDate.date(from: "2026-12-22")!
        let range = ProfileExtraDate.birthdayRange(now: now)
        XCTAssertEqual(ProfileExtraDate.string(from: range.minimum), "1961-01-01")
        XCTAssertEqual(ProfileExtraDate.string(from: range.maximum), "2008-12-22")
    }

    func testRegionCatalogLoadsAllProvinces() {
        let catalog = ProfileRegionCatalog.shared
        XCTAssertEqual(catalog.provinces.count, 34)
        let guangdong = catalog.provinces.first { $0.name == "广东省" }
        XCTAssertNotNil(guangdong)
        let guangzhou = guangdong?.cities.first { $0.name == "广州市" }
        XCTAssertNotNil(guangzhou)
        XCTAssertTrue(guangzhou?.districts.contains("天河区") ?? false)
    }

    func testRegionSelectionMatchesShortNames() {
        let matched = ProfileRegionCatalog.shared.selection(
            provinceName: "广东",
            cityName: "广州",
            countyName: "天河区"
        )
        XCTAssertEqual(matched?.provinceName, "广东省")
        XCTAssertEqual(matched?.cityName, "广州市")
        XCTAssertEqual(matched?.countyName, "天河区")
    }

    func testSelectionDisplayDeduplicatesMunicipality() {
        let selection = ProfileRegionSelection(
            provinceName: "北京市",
            cityName: "北京市",
            countyName: "朝阳区"
        )
        XCTAssertEqual(selection.displayText, "北京市 朝阳区")
    }

    func testRegionParametersPreserveExistingDetail() {
        let selection = ProfileRegionSelection(
            provinceName: "广东省",
            cityName: "广州市",
            countyName: "天河区"
        )
        let detail = ProfileExtraLocationDetail(
            detailedAddress: "体育西路 1 号",
            longitude: "113.3",
            dimensionality: "23.1"
        )
        let params = ProfileExtrasService.regionParameters(selection: selection, detail: detail)
        XCTAssertEqual(params["provinceName"], "广东省")
        XCTAssertEqual(params["cityName"], "广州市")
        XCTAssertEqual(params["countyName"], "天河区")
        XCTAssertEqual(params["detailedAddress"], "体育西路 1 号")
        XCTAssertEqual(params["longitude"], "113.3")
        XCTAssertEqual(params["dimensionality"], "23.1")
    }

    func testRegionParametersSkipEmptyDetail() {
        let selection = ProfileRegionSelection(provinceName: "北京市", cityName: "北京市", countyName: "东城区")
        let detail = ProfileExtraLocationDetail(detailedAddress: nil, longitude: "", dimensionality: nil)
        let params = ProfileExtrasService.regionParameters(selection: selection, detail: detail)
        XCTAssertNil(params["detailedAddress"])
        XCTAssertNil(params["longitude"])
        XCTAssertNil(params["dimensionality"])
    }

    func testLocationDetailReadsNestedCenter() {
        let center = JSONObject([
            "userExtend": [
                "detailedAddress": "体育西路 1 号",
                "longitude": "113.3",
                "dimensionality": "23.1"
            ]
        ])
        let detail = ProfileExtraLocationDetail(center: center)
        XCTAssertEqual(detail.detailedAddress, "体育西路 1 号")
        XCTAssertEqual(detail.longitude, "113.3")
        XCTAssertEqual(detail.dimensionality, "23.1")
    }
}
