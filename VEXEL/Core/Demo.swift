import Foundation

/// The approved prototype ships 14 sample videos, 10 channels and local artwork.
/// `-nxDemo` (launch argument) serves that content instead of the network, so the
/// screenshots produced by CI show exactly the approved design.
enum Demo {
    static var isOn: Bool {
        ProcessInfo.processInfo.arguments.contains("-nxDemo")
    }

    struct Ch {
        let id: String, name: String, nameEn: String, handle: String, subs: Int, av: String
        var display: String { Loc.shared.isRTL ? name : nameEn }
        /// prototype AVLETTER / AVCOL
        var letter: String {
            switch id {
            case "UCphys": return "ف"
            case "UCquran": return "ق"
            case "UCkitchen": return "م"
            case "UCkora": return "ك"
            case "UCtech": return "ت"
            case "UChist": return "خ"
            case "UCcalli": return "خ"
            case "UCstudy": return "س"
            case "UCdev": return "ه"
            default: return "ص"
            }
        }
        var colors: (String, String) {
            switch id {
            case "UCphys": return ("A8C6F0", "6E93C8")
            case "UCquran": return ("CFE3B8", "7FA36A")
            case "UCkitchen": return ("F0C6A8", "C88F6E")
            case "UCkora": return ("A8F0D2", "5FA88A")
            case "UCtech": return ("C6B8F0", "8A6EC8")
            case "UChist": return ("F0DDA8", "C8A86E")
            case "UCcalli": return ("F0B8C6", "C86E8A")
            case "UCstudy": return ("B8E6F0", "6EA8C8")
            case "UCdev": return ("D8C6F0", "9A6EC8")
            default: return ("F0B8B8", "C86E6E")
            }
        }
        /// Latin initial used while the interface runs in English
        var letterEn: String {
            switch id {
            case "UCphys": return "P"
            case "UCquran": return "Q"
            case "UCkitchen": return "O"
            case "UCkora": return "E"
            case "UCtech": return "T"
            case "UChist": return "H"
            case "UCcalli": return "A"
            case "UCstudy": return "S"
            case "UCdev": return "D"
            default: return "L"
            }
        }
        var avatarSpec: String {
            // the bundled artwork the prototype shipped: a real picture, so the
            // demo screens show the same thing the live feed shows
            "asset:\(av)"
        }
        /// prototype: number of new videos shown as a badge on the subscriptions strip
        var n: Int {
            switch id {
            case "UCquran": return 3
            case "UCkitchen": return 1
            case "UCkora": return 2
            case "UCcalli": return 1
            case "UCstudy": return 4
            default: return 0
            }
        }
        var short: String { name.components(separatedBy: " — ").first ?? name }
        var shortEn: String { nameEn.components(separatedBy: " — ").first ?? nameEn }
        var shortDisplay: String { Loc.shared.isRTL ? short : shortEn }
    }

    static let channels: [Ch] = [
        Ch(id: "UCphys",  name: "دروس الفيزياء — م. كريم", nameEn: "Physics Lessons — Kareem",        handle: "@physics.karim",   subs: 248_000,   av: "av01"),
        Ch(id: "UCquran", name: "تفسير القرآن — د. أحمد الشريف", nameEn: "Quran Tafsir — Dr. Ahmed El-Sherif",   handle: "@tafseer.shareef", subs: 1_200_000, av: "av02"),
        Ch(id: "UCkitchen", name: "مطبخ أم يوسف", nameEn: "Om Youssef's Kitchen",                 handle: "@om.youssef",      subs: 640_000,   av: "av03"),
        Ch(id: "UCkora",  name: "كورة مصر", nameEn: "Egypt Football",                       handle: "@kora.masr",       subs: 890_000,   av: "av04"),
        Ch(id: "UCtech",  name: "تقنية بالعربي", nameEn: "Tech in Arabic",                  handle: "@tech.arabi",      subs: 412_000,   av: "av05"),
        Ch(id: "UChist",  name: "تاريخ بلا حشو", nameEn: "History, No Filler",                  handle: "@history.raw",     subs: 305_000,   av: "av06"),
        Ch(id: "UCcalli", name: "الخط العربي — أ. مروة", nameEn: "Arabic Calligraphy — Marwa",           handle: "@calligraphy.marwa", subs: 96_000,  av: "av07"),
        Ch(id: "UCstudy", name: "مذاكرة ذكية", nameEn: "Smart Study",                    handle: "@smart.study",     subs: 520_000,   av: "av08"),
        Ch(id: "UCdev",   name: "هندسة البرمجيات", nameEn: "Software Engineering",                handle: "@softeng.ar",      subs: 178_000,   av: "av09"),
        Ch(id: "UChealth", name: "صحة بسيطة — د. ليلى", nameEn: "Simple Health — Dr. Laila",            handle: "@health.simple",   subs: 233_000,   av: "av10")
    ]

    private struct Row {
        let id: String, title: String, titleEn: String, ch: String, views: Int, when: String, whenEn: String, dur: Int, img: String, progress: Double
        var display: String { Loc.shared.isRTL ? title : titleEn }
    }

    private static let rows: [Row] = [
        Row(id: "demo01", title: "أصعب 5 مسائل في الفيزياء الحديثة — وحلّها خطوة بخطوة", titleEn: "The 5 hardest problems in modern physics — solved step by step", ch: "UCphys", views: 42_000, when: "قبل يومين", whenEn: "2 days ago", dur: 1104, img: "thumb01", progress: 0),
        Row(id: "demo02", title: "سورة الكهف — تلاوة هادئة مع التفسير الميسر", titleEn: "Surah Al-Kahf — calm recitation with a simplified tafsir", ch: "UCquran", views: 312_000, when: "قبل 3 أيام", whenEn: "3 days ago", dur: 2467, img: "thumb14", progress: 0.62),
        Row(id: "demo03", title: "كيكة العسل بثلاث مكوّنات — أسهل طريقة وأضمن نتيجة", titleEn: "Three-ingredient honey cake — the easiest reliable method", ch: "UCkitchen", views: 98_000, when: "قبل 5 ساعات", whenEn: "5 hours ago", dur: 552, img: "thumb03", progress: 0),
        Row(id: "demo04", title: "تحليل مباراة الأهلي والزمالك — الأخطاء اللي غيّرت النتيجة", titleEn: "Al Ahly vs Zamalek — the mistakes that changed the result", ch: "UCkora", views: 456_000, when: "قبل 12 ساعة", whenEn: "12 hours ago", dur: 876, img: "thumb08", progress: 0),
        Row(id: "demo05", title: "أرخص لابتوب للبرمجة في 2026 — اختبار حقيقي مش مواصفات ورق", titleEn: "The cheapest laptop for programming in 2026 — a real test, not a spec sheet", ch: "UCtech", views: 67_000, when: "قبل يوم", whenEn: "1 day ago", dur: 1325, img: "thumb11", progress: 0),
        Row(id: "demo06", title: "ليه سقطت الأندلس؟ الحكاية كاملة في 15 دقيقة", titleEn: "Why did Al-Andalus fall? The full story in 15 minutes", ch: "UChist", views: 1_100_000, when: "قبل أسبوع", whenEn: "1 week ago", dur: 948, img: "thumb13", progress: 0),
        Row(id: "demo07", title: "تعلّم خط الرقعة في 20 دقيقة — الدرس الأول", titleEn: "Learn Ruqʿah script in 20 minutes — lesson one", ch: "UCcalli", views: 24_000, when: "قبل 4 أيام", whenEn: "4 days ago", dur: 1231, img: "thumb06", progress: 0),
        Row(id: "demo08", title: "خطة مراجعة 7 أيام قبل الامتحان — جدول جاهز للتحميل", titleEn: "A 7-day revision plan before the exam — a schedule you can download", ch: "UCstudy", views: 189_000, when: "قبل 6 أيام", whenEn: "6 days ago", dur: 707, img: "thumb07", progress: 0),
        Row(id: "demo09", title: "شرح Clean Architecture بمثال عملي بالعربي", titleEn: "Clean Architecture explained with a practical example", ch: "UCdev", views: 35_000, when: "قبل 3 أسابيع", whenEn: "3 weeks ago", dur: 1639, img: "thumb10", progress: 0),
        Row(id: "demo10", title: "7 عادات بتظبط نومك في أسبوع — من غير منوّمتات", titleEn: "7 habits that fix your sleep in a week — without sleep aids", ch: "UChealth", views: 78_000, when: "قبل يومين", whenEn: "2 days ago", dur: 534, img: "thumb12", progress: 0),
        Row(id: "demo11", title: "مراجعة ليلة الامتحان — تفاضل وتكامل من الصفر", titleEn: "Night-before revision — calculus from scratch", ch: "UCstudy", views: 220_000, when: "قبل 9 ساعات", whenEn: "9 hours ago", dur: 4360, img: "thumb05", progress: 0),
        Row(id: "demo12", title: "إزاي تفك أي APK وتفهمه — أدوات مجانية وخطوات عملية", titleEn: "How to unpack any APK and understand it — free tools, real steps", ch: "UCtech", views: 54_000, when: "قبل 5 أيام", whenEn: "5 days ago", dur: 1143, img: "thumb02", progress: 0),
        Row(id: "demo13", title: "الدرس الرابع: الحركة في بعدين — مسائل محلولة", titleEn: "Lesson four: motion in two dimensions — worked problems", ch: "UCphys", views: 12_000, when: "قبل 5 أيام", whenEn: "5 days ago", dur: 1990, img: "thumb04", progress: 0),
        Row(id: "demo14", title: "أذكار الصباح بصوت هادئ — 15 دقيقة", titleEn: "Morning adhkar — 15 quiet minutes", ch: "UCquran", views: 204_000, when: "قبل شهر", whenEn: "1 month ago", dur: 902, img: "thumb09", progress: 0)
    ]

    private static func channel(_ id: String) -> Ch? { channels.first { $0.id == id } }

    private static func item(_ r: Row) -> PipedVideoItem {
        var it = PipedVideoItem()
        it.type = "stream"
        it.url = "/watch?v=\(r.id)"
        it.title = r.display
        it.thumbnail = "asset:\(r.img)"
        it.uploaderName = channel(r.ch)?.display
        it.uploaderUrl = "/channel/\(r.ch)"
        it.uploaderAvatar = channel(r.ch)?.avatarSpec ?? "letter:ن:A8C6F0:6E93C8"
        it.duration = r.dur
        it.views = r.views
        it.uploadedDate = Loc.shared.isRTL ? r.when : r.whenEn
        it.uploaded = Int(Date().timeIntervalSince1970) - 86_400
        it.uploaderVerified = true
        it.progress = r.progress
        return it
    }

    static var videos: [PipedVideoItem] { rows.map { item($0) } }

    static func video(_ id: String) -> PipedVideoItem? {
        guard let r = rows.first(where: { $0.id == id }) else { return nil }
        return item(r)
    }

    static func search(_ q: String) -> [PipedVideoItem] {
        let query = q.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return videos }
        return videos.filter { ($0.title ?? "").localizedCaseInsensitiveContains(query) }
    }

    static func channelInfo(_ id: String) -> PipedChannel? {
        guard let c = channel(id) else { return nil }
        var ch = PipedChannel()
        ch.id = c.id
        ch.name = c.display
        ch.avatarUrl = c.avatarSpec
        ch.subscriberCount = c.subs
        ch.description = Loc.shared.isRTL
            ? "\(c.name) — \(c.handle)\nقناة تجريبية جوه نسخة الديمو من VEXEL."
            : "\(c.nameEn) — \(c.handle)\nA sample channel inside the VEXEL demo build."
        ch.verified = true
        ch.bannerUrl = "asset:thumb0\(Demo.channels.firstIndex(where: { $0.id == id }).map { ($0 % 9) + 1 } ?? 1)"
        ch.relatedStreams = videos.filter { $0.channelID == id }
        return ch
    }

    /// Maps a demo video id back to its bundled artwork (saved/history rows store ids only).
    static func thumbAsset(for id: String) -> String? {
        rows.first { $0.id == id }?.img
    }

    static func streamInfo(_ id: String) -> PipedStreamInfo? {
        guard let r = rows.first(where: { $0.id == id }) else { return nil }
        var s = PipedStreamInfo()
        s.title = r.display
        s.description = Loc.shared.isRTL
            ? "الفيديو ده بيتشغّل من غير إعلانات، مباشرة من محرّك يوتيوب نفسه (InnerTube) — من غير سيرفر وسيط ولا حساب.\n\nالوصف هنا نص تجريبي عشان تشوف شكل الكارت."
            : "This video plays with no ads, straight from the engine YouTube itself uses (InnerTube): no middle server and no account.\n\nThis description is sample text so the card can be reviewed."
        s.uploader = channel(r.ch)?.display
        s.uploaderUrl = "/channel/\(r.ch)"
        s.uploaderAvatar = channel(r.ch)?.avatarSpec ?? "letter:ن:A8C6F0:6E93C8"
        s.thumbnailUrl = "asset:\(r.img)"
        s.duration = r.dur
        s.views = r.views
        s.likes = 1_200
        s.uploaded = Int(Date().timeIntervalSince1970) - 86_400 * 2
        s.uploaderSubscriberCount = channel(r.ch)?.subs
        s.relatedStreams = videos.filter { $0.videoID != id }
        // demo-only stream list so the download sheet can be reviewed
        let demoFormats: [(String, Int, Bool)] = [("2160p", 1_400_000_000, true), ("1440p", 820_000_000, true),
                                                  ("1080p", 410_000_000, true), ("720p", 96_000_000, false),
                                                  ("360p", 34_000_000, false), ("144p", 11_000_000, false)]
        s.videoStreams = demoFormats.map { q, size, only in
            var f = PipedStream()
            f.url = "demo://\(id)/\(q)"
            f.quality = q
            f.contentLength = size
            f.videoOnly = only
            f.muxed = !only
            f.mimeType = "video/mp4"
            return f
        }
        var audio = PipedStream()
        audio.url = "demo://\(id)/audio"
        audio.quality = "audio"
        audio.contentLength = 18_000_000
        audio.bitrate = 128_000
        audio.mimeType = "audio/mp4"
        s.audioStreams = [audio]
        return s
    }

    static var comments: [PipedComment] {
        let bodies: [(String, String)] = Loc.shared.isRTL ? [
            ("أحمد مصطفى", "شرح ممتاز بجد، أول مرة أفهم الجزء ده بالوضوح ده. شكرًا!"),
            ("مريم ع.", "محتاجين جزء تاني يكمل الموضوع 🙏"),
            ("Kareem H.", "أنا شفت الفيديو مرتين والله، الجودة عالية جدًا."),
            ("سلمى", "الوقت اللي قعدت أذاكر فيه ضاع قبل كده، الفيديو ده ظبط الدنيا."),
            ("Omar Zaki", "اللي جاي أحسن، مستنيين الحلقة الجديدة.")
        ] : [
            ("Ahmed Mostafa", "Genuinely excellent explanation. First time this topic made sense to me. Thank you!"),
            ("Mariam A.", "We need a second part to finish the topic 🙏"),
            ("Kareem H.", "I watched this twice — the quality is really high."),
            ("Salma", "I used to waste so much study time before this. It fixed my workflow."),
            ("Omar Zaki", "It only gets better. Waiting for the next episode.")
        ]
        return bodies.enumerated().map { i, c in
            var p = PipedComment()
            p.author = c.0
            p.commentId = "c\(i)"
            p.commentText = c.1
            p.commentedTime = Loc.shared.isRTL ? (i == 0 ? "قبل ساعة" : "قبل \(i + 1) أيام") : (i == 0 ? "1 hour ago" : "\(i + 1) days ago")
            p.likeCount = [412, 128, 96, 61, 33][i]
            p.replyCount = [12, 4, 0, 2, 0][i]
            p.verified = i == 0
            return p
        }
    }

    static var subscriptions: [ChannelLite] {
        [channels[0], channels[1], channels[2], channels[3], channels[4]].map {
            ChannelLite(id: $0.id, name: $0.display, avatar: "asset:\($0.av)", subscribers: $0.subs)
        }
    }

    static var playlists: [LocalPlaylist] {
        [LocalPlaylist(name: Loc.shared.isRTL ? "مراجعة الفيزياء" : "Physics revision", videos: videos.prefix(4).map { v in
            VideoLite(id: v.videoID ?? "", title: v.displayTitle, channelName: v.uploaderName ?? "",
                      channelID: v.channelID, duration: v.duration, viewedAt: nil, progress: nil)
        })]
    }
}
