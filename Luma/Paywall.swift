import SwiftUI

struct Paywall: View {
    @EnvironmentObject var m: Store
    var body: some View {
        Screen {
            Bar("Luma Plus") { m.closePay() }.overlay(alignment: .trailing) {
                Button("恢复购买") { m.panel = "recover" }.font(.subheadline)
            }
            if let plan = m.d.plan, !m.selectingPlan {
                Banner(m.d.art, "我的会员", "Luma Plus")
                heading(
                    plan.source == "示例" ? "示例会员" : (!m.plusOn ? "模拟方案已到期" : plan.cancelled ? "续订已关闭" : "7 天模拟试用中"))
                if plan.source == "示例" {
                    Text("退出示例会恢复之前的资料。")
                    primary("切换到免费版") { m.freeMode() }
                } else {
                    VStack(spacing: 18) {
                        LabeledContent("模拟渠道", value: plan.source)
                        LabeledContent("方案", value: price(plan.option))
                        LabeledContent(plan.cancelled || !m.plusOn ? "权益结束" : "预计首扣", value: day(plan.end))
                    }.tile()
                    Text("仅演示续订状态。不会发送订单或扣费，试用结束后原型恢复免费版。").dim()
                    if !m.plusOn {
                        primary("重新选择方案") {
                            m.selectingPlan = true
                            m.event("展示方案")
                        }
                    } else if plan.cancelled {
                        primary("恢复模拟续订") { m.d.plan?.cancelled = false }
                    } else {
                        primary("管理" + plan.source + "订阅") { m.panel = "manage" }
                    }
                }
                Button("关联其他订单") { m.panel = "web" }
                Button("返回轻屿") { m.closePay() }
            } else {
                Banner(m.d.art)
                Text("A letter from Luma").font(serif(19)).foregroundStyle(gold)
                heading((m.d.name.isEmpty ? "" : m.d.name + "，") + "给未来的你")
                if m.payTarget == .first, let o = m.firstLetter { Text("你写下的「\(o.title)」已经有了开头。").dim() }
                Text(m.d.invited ? "已领取邀请明信片，片段和五篇馆藏永久免费。" : "片段和四篇馆藏永久免费。Plus 会把你的愿望写成更多故事。").dim()
                VStack(alignment: .leading, spacing: 11) {
                    Label("完整收听定制来信和全部馆藏", systemImage: "headphones")
                    Label("每天定制新故事，随时改写情节", systemImage: "pencil")
                    Label("开启 21 天练习，记录每一次坚持", systemImage: "flag")
                }.font(.subheadline)
                VStack(spacing: 9) { ForEach(plans, id: \.self) { p in option(p) } }
                VStack(spacing: 12) {
                    LabeledContent("今日 · 开始 7 天试用", value: "¥0")
                    Divider()
                    LabeledContent(day(plus(m.now, 7)) + " · 模拟首扣", value: price(m.choice))
                }.font(.subheadline)
                primary("模拟免费试用 7 天", "arrow.right") { m.panel = "trial" }
                Text("以上为续费演示，不会扣费。7 天后恢复免费版。可在「我的 → 会员管理」演练取消续订。").dim()
                Toggle("暂不订阅时，一天后回到首页提醒我一次", isOn: $m.d.offerNotice).font(.subheadline)
                HStack {
                    Button(m.d.team && m.payTarget == .first ? "先听免费片段" : "暂不订阅") { m.closePay() }
                    Spacer()
                    Button("说明与隐私") { m.panel = "terms" }
                }
            }
        }
    }
    func option(_ p: String) -> some View {
        let selected = m.choice == p
        return Button {
            m.choice = p
            if !m.d.payDraft.isEmpty {
                m.d.payDraft = p
                m.flush()
            }
        } label: {
            HStack {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.title2)
                VStack(alignment: .leading) {
                    Text(p + (p == "年付" ? "  省约 41%" : ""))
                    Text(p == "年付" ? "约 ¥16.50 / 月" : p == "月付" ? "每月扣费一次" : "按周体验").dim()
                }
                Spacer()
                Text(price(p)).bold()
            }.padding(13).background(selected ? sky : .white, in: RoundedRectangle(cornerRadius: 18)).overlay(
                RoundedRectangle(cornerRadius: 18).stroke(ink.opacity(selected ? 0.9 : 0.15)))
        }.accessibilityLabel(p)
    }
}
struct EntryPanel: View {
    @EnvironmentObject var m: Store
    @State var code = ""
    @State var portrait = false
    @State var order = ""
    func redeem() -> Bool {
        if m.d.invited { return true }
        if code.clean.uppercased() != "LUMA21" {
            m.tip("体验码为 LUMA21，留空也可继续")
            return false
        }
        m.d.invited = true
        m.event("兑换邀请")
        return true
    }
    var body: some View {
        switch m.panel {
        case "start":
            Banner(m.scene, book.stories[m.scene].title, "Before we begin")
            Text("默认 6 问，可在首题切换 19 问场景版。回答只存在本机，除了愿望都可跳过。").dim()
            if m.d.invited {
                Label("已收下邀请礼物 · 第一位客人", systemImage: "gift")
            } else {
                HStack {
                    field("选填邀请码 · LUMA21", $code, 16)
                    Button("领取") { _ = redeem() }
                }
            }
            Toggle("人物与生活访谈 · 19 问", isOn: $portrait)
            Toggle("先看团队来信与方案，再试听", isOn: $m.d.team)
            Toggle("没写完时，提醒我继续", isOn: $m.d.quizNotices)
            primary(m.d.invited ? "开始写信" : "无需邀请码，开始写信", "arrow.right") {
                if !code.clean.isEmpty && !redeem() { return }
                if !m.d.invited { m.event("跳过邀请") }
                m.begin(portrait)
            }.accessibilityIdentifier("begin")
            Button("已有账号或网页订单？") { m.panel = "recover" }
            Button("使用说明与隐私") { m.panel = "terms" }
        case "terms":
            Text("轻屿根据你的选择和本地文字模板组合来信。无需真实账号，不上传作答、日记或照片，不会发起支付。")
            Text("内置故事使用 Qwen3 生成的配音。定制来信由这台 Mac 的本地语音服务处理，不发送到云端。选择录音时才请求麦克风访问。样本仅供回听，不会克隆声音。回访提醒只在应用内出现。")
            Text("分享前可预览内容。通过「我的 → 偏好与数据」可清除本机资料。").dim()
            primary("知道了") { m.close() }
        case "recover":
            Text("仅使用本机资料和示例身份，无需输入登录凭证。").dim()
            row("恢复本机购买", "arrow.counterclockwise", m.plusOn ? "可恢复 Plus" : "未找到有效订阅") {
                if m.plusOn {
                    m.close()
                    if m.page == .welcome { m.free() }
                    m.tip("已恢复本机会员")
                } else {
                    m.panel = "missing"
                }
            }
            row("Apple 账号关联", "person.crop.circle") { m.panel = "account" }
            row("关联网页订单", "globe") { m.panel = "web" }
        case "missing":
            Text("可关联网页示例订单，或返回继续免费体验。")
            primary("关联网页订单") { m.panel = "web" }
            Button("返回") { m.panel = "recover" }
        case "web":
            if m.plusOn {
                Text("本机已有有效方案，请勿重复订阅。")
                primary("知道了") { m.close() }
            } else {
                Text("请输入示例订单 LUMA-WEB。请勿输入真实订单。")
                field("LUMA-WEB", $order, 18)
                primary("关联示例订单") {
                    if order.clean.uppercased() == "LUMA-WEB" { m.activate(true) } else { m.tip("请核对示例订单号") }
                }
                Button("返回") { m.panel = "recover" }
            }
        case "account":
            Text("仅模拟本机身份关联，不会打开 Apple 登录或同步真实资料。解除关联会保留本机记录。")
            primary(m.d.linked ? "解除示例关联" : "确认关联示例身份") {
                if m.commit({ $0.linked.toggle() }) {
                    m.close()
                    if m.page == .welcome && m.d.linked { m.free() }
                    m.tip(m.d.linked ? "已关联本机示例身份" : "已解除示例关联")
                }
            }
            Button("取消") { m.close() }
        case "trial":
            Text("今天免费，\(day(plus(m.now,7))) 模拟首扣 \(price(m.choice))。")
            Text("这里只会更改原型的会员状态。无需绑定支付方式，也不会开通任何真实试用。").dim()
            primary("确认体验 Plus") { m.activate(false) }
            Button("返回选择") { m.close() }
        case "manage":
            if let p = m.d.plan { Text("仅更改本机方案。关闭后仍可使用至 \(day(p.end))。") }
            primary("保留方案") { m.close() }
            Button("取消模拟续订") {
                m.ask("关闭模拟续订？", "已获得的模拟试用时间会保留。", "确认关闭") {
                    m.d.plan?.cancelled = true
                    m.event("取消续订")
                    m.close()
                }
            }
        default: EmptyView()
        }
    }
}
