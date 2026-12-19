import XCTest

@MainActor final class LumaUITests: XCTestCase {
    private func start() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["LUMA_TEST_PROFILE"] = UUID().uuidString
        app.launch()
        return app
    }
    private func tap(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let b = app.buttons[label].firstMatch
        guard b.exists || b.waitForExistence(timeout: 6) else {
            print(app.debugDescription.prefix(3500))
            XCTFail("未显示 \(label)", file: file, line: line)
            return
        }
        if !b.isHittable && b.frame.midY > app.frame.maxY - 70 { app.swipeUp() }
        b.tap()
    }
    private func see(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let element = app.staticTexts[label].firstMatch
        XCTAssertTrue(
            element.exists || element.waitForExistence(timeout: 5), "未显示 \(label)", file: file, line: line)
    }
    private func expectPlayback(_ app: XCUIApplication, after seconds: Int) {
        let time = app.staticTexts["timeElapsed"].firstMatch
        let playing = NSPredicate { element, _ in
            guard let label = (element as? XCUIElement)?.label else { return false }
            let parts = label.split(separator: ":").compactMap { Int($0) }
            return parts.count == 2 && parts[0] * 60 + parts[1] >= seconds
        }
        let condition = XCTNSPredicateExpectation(predicate: playing, object: time)
        XCTAssertEqual(XCTWaiter.wait(for: [condition], timeout: 75), .completed)
    }
    func testNarrators() {
        let app = start()
        tap(app, "切换音色")
        for name in ["晚宁", "远川", "晴夏"] {
            let button = app.buttons["试听" + name].firstMatch
            tap(app, "试听" + name)
            let heard = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "value == %@", "正在试听"), object: button)
            XCTAssertEqual(XCTWaiter.wait(for: [heard], timeout: 4), .completed)
        }
        tap(app, "完成")
        app.terminate()
        app.launch()
        let choice = app.buttons["切换音色"].firstMatch
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        XCTAssertEqual(choice.value as? String, "晴夏")
        tap(app, "进入示例")
        tap(app, "tab1")
        tap(app, "story-0")
        see(app, "0:45")
        expectPlayback(app, after: 1)
        tap(app, "前进 10 秒")
        tap(app, "切换音色")
        tap(app, "试听晚宁")
        tap(app, "完成")
        see(app, "0:33")
        tap(app, "播放")
        expectPlayback(app, after: 13)
        tap(app, "暂停")
    }
    func testFullStoryForEachVoice() {
        for name in ["晚宁", "晴夏", "远川"] {
            let app = start()
            tap(app, "切换音色")
            tap(app, "试听" + name)
            tap(app, "完成")
            tap(app, "进入示例")
            tap(app, "tab1")
            tap(app, "story-2")
            XCTAssertEqual(app.buttons["切换音色"].firstMatch.value as? String, name)
            expectPlayback(app, after: 22)
            XCTAssertTrue(app.buttons["查看 21 天练习"].firstMatch.waitForExistence(timeout: 40))
            app.terminate()
        }
    }
    func testCustomNarration() {
        let app = start()
        tap(app, "进入示例")
        tap(app, "去远方住一段时间")
        tap(app, "生成四个标题")
        tap(app, "清晨的第一束光 · 去远方住一段时间")
        tap(app, "写成来信")
        see(app, "正在收听")
        tap(app, "播放")
        expectPlayback(app, after: 8)
        tap(app, "切换音色")
        tap(app, "试听远川")
        tap(app, "完成")
        tap(app, "播放")
        expectPlayback(app, after: 12)
        tap(app, "暂停")
    }
    func testOnboardingAndMembership() {
        let app = start()
        tap(app, "写下我的愿望")
        tap(app, "begin")
        tap(app, "拥有自己的小店")
        tap(app, "继续")
        see(app, "这一刻，最珍贵的是什么？")
        app.terminate()
        app.launch()
        tap(app, "继续上次填写")
        see(app, "这一刻，最珍贵的是什么？")
        for index in 0..<5 {
            tap(app, "跳过")
            if index == 0 { see(app, "此刻，你想放下什么？") }
        }
        tap(app, "免费试听")
        XCTAssertTrue(app.buttons["暂停试听"].firstMatch.waitForExistence(timeout: 70))
        tap(app, "暂停试听")
        tap(app, "解锁完整故事")
        tap(app, "月付")
        tap(app, "模拟免费试用 7 天")
        tap(app, "返回选择")
        tap(app, "模拟免费试用 7 天")
        tap(app, "确认体验 Plus")
        see(app, "正在收听")
        tap(app, "故事全文")
        see(app, "故事全文")
        tap(app, "关闭")
        tap(app, "tab4")
        tap(app, "会员管理")
        see(app, "7 天模拟试用中")
        tap(app, "管理App Store订阅")
        tap(app, "取消模拟续订")
        tap(app, "确认关闭")
        see(app, "续订已关闭")
        tap(app, "恢复模拟续订")
        see(app, "7 天模拟试用中")
    }
    func testTabsAudioAndWriting() {
        let app = start()
        tap(app, "进入示例")
        tap(app, "tab1")
        tap(app, "story-0")
        see(app, "正在收听")
        tap(app, "前进 10 秒")
        tap(app, "前进 10 秒")
        tap(app, "前进 10 秒")
        tap(app, "暂停")
        tap(app, "播放队列")
        tap(app, "挑选下一篇")
        tap(app, "山间微光")
        tap(app, "下一首")
        see(app, "山间微光")
        tap(app, "tab2")
        tap(app, "下一张")
        tap(app, "写进日记")
        tap(app, "保存日记")
        tap(app, "tab3")
        tap(app, "添加愿景")
        tap(app, "山间微光")
        tap(app, "返回")
        tap(app, "保存草稿并离开")
        tap(app, "草稿 1")
        tap(app, "未命名愿景")
        tap(app, "返回")
        tap(app, "tab4")
        tap(app, "21 天练习")
        tap(app, "选择提醒与练习内容")
        tap(app, "跳过提醒，直接开始")
        tap(app, "统计")
        see(app, "收听足迹")
        see(app, "连续 1 天")
        tap(app, "tab4")
        tap(app, "个人资料与人物")
        tap(app, "重要人物")
        tap(app, "添加人物")
        tap(app, "关闭")
        tap(app, "tab4")
        tap(app, "声音与姓名读音")
        tap(app, "录制姓名读音")
        tap(app, "取消")
        tap(app, "tab4")
        tap(app, "本机体验记录")
        tap(app, "过 21 天")
        tap(app, "tab4")
        tap(app, "21 天练习")
        see(app, "回望这段旅程")
    }
    func testCreationRecoveryAndArchives() {
        let app = start()
        tap(app, "进入示例")
        tap(app, "tab4")
        tap(app, "本机体验记录")
        tap(app, "下次创作失败")
        tap(app, "tab0")
        tap(app, "去远方住一段时间")
        tap(app, "生成四个标题")
        see(app, "暂未收到标题，可重新尝试。未扣额度。")
        tap(app, "生成四个标题")
        tap(app, "清晨的第一束光 · 去远方住一段时间")
        tap(app, "写成来信")
        see(app, "正在收听")
        tap(app, "故事操作")
        tap(app, "menuLike")
        tap(app, "tab4")
        tap(app, "我的愿望")
        tap(app, "在海边开一家独立书店")
        tap(app, "编辑愿望")
        tap(app, "记录愿望实现")
        tap(app, "保存记录")
        see(app, "感恩与愿望实现")
        tap(app, "在海边开一家独立书店")
        tap(app, "编辑记录")
        tap(app, "换一张插画")
        tap(app, "保存记录")
        tap(app, "tab4")
        tap(app, "我的日记")
        tap(app, "开始写日记")
        tap(app, "引导式书写")
        tap(app, "返回")
        tap(app, "tab4")
        tap(app, "退出示例")
        see(app, "你想听见怎样的未来？")
    }

    func testDeepPaths() {
        for portrait in [false, true] {
            let app = start()
            tap(app, "写下我的愿望")
            if portrait {
                app.switches["人物与生活访谈 · 19 问"].firstMatch.tap()
                app.switches["先看团队来信与方案，再试听"].firstMatch.tap()
            }
            tap(app, "begin")
            if !portrait { app.switches["深度定制 · 19 问"].firstMatch.tap() }
            for index in 0..<19 {
                if index == (portrait ? 6 : 0) {
                    tap(app, "拥有自己的小店")
                    tap(app, "继续")
                } else {
                    tap(app, "跳过")
                }
            }
            if portrait { tap(app, "先听免费片段") }
            tap(app, "保存片段，先免费使用")
            tap(app, "tab1")
            tap(app, "我的来信")
            XCTAssertTrue(app.buttons["拥有自己的小店"].firstMatch.waitForExistence(timeout: 3))
            app.terminate()
        }
    }

    func testPlaylist() {
        let app = start()
        tap(app, "进入示例")
        tap(app, "tab1")
        tap(app, "story-0")
        tap(app, "暂停")
        tap(app, "故事操作")
        tap(app, "加入播放列表")
        tap(app, "新建播放列表")
        let name = app.textFields["给列表起个名字"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 4))
        name.tap()
        name.typeText("Morning")
        tap(app, "保存列表")
        tap(app, "tab1")
        tap(app, "列表")
        tap(app, "Morning")
        tap(app, "选择故事")
        tap(app, "山间微光")
        tap(app, "保存选择 · 2")
        tap(app, "列表循环")
        tap(app, "按顺序播放")
        see(app, "海风来信")
        tap(app, "下一首")
        see(app, "山间微光")
        tap(app, "下一首")
        see(app, "海风来信")
    }

    func testWebsiteOrder() {
        let app = start()
        tap(app, "找回账号与购买")
        tap(app, "Apple 账号关联")
        tap(app, "确认关联示例身份")
        tap(app, "tab1")
        tap(app, "story-4")
        tap(app, "暂不订阅")
        tap(app, "tab4")
        tap(app, "个人资料与人物")
        tap(app, "恢复购买与关联网页订单")
        tap(app, "关联网页订单")
        let entry = app.textFields["LUMA-WEB"].firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 4))
        entry.tap()
        entry.typeText("LUMA-WEB")
        tap(app, "关联示例订单")
        see(app, "个人资料")
        tap(app, "tab4")
        tap(app, "会员管理")
        tap(app, "管理网页订单订阅")
        tap(app, "保留方案")
        tap(app, "返回轻屿")
        tap(app, "tab1")
        tap(app, "story-4")
        see(app, "正在收听")
    }

}
