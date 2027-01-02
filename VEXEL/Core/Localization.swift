import Foundation
import SwiftUI

enum AppLang: String, CaseIterable, Identifiable {
    case ar, en, fr, de, es, tr, ru, id, ur, fa, pt, it, hi, ms

    var id: String { rawValue }

    /// Each language names itself.
    var label: String {
        switch self {
        case .ar: return "العربية"
        case .en: return "English"
        case .fr: return "Français"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .tr: return "Türkçe"
        case .ru: return "Русский"
        case .id: return "Bahasa Indonesia"
        case .ur: return "اردو"
        case .fa: return "فارسی"
        case .pt: return "Português"
        case .it: return "Italiano"
        case .hi: return "हिन्दी"
        case .ms: return "Bahasa Melayu"
        }
    }

    var isRTL: Bool { self == .ar || self == .ur || self == .fa }
}

/// Numbers, sizes and speeds in the language the interface is running in, so an
/// English screen never shows Arabic-Indic digits or Arabic units.
enum Fmt {
    static var isArabic: Bool { Loc.shared.lang == .ar }
    static var locale: Locale { Locale(identifier: isArabic ? "ar_EG" : "en_US") }

    static func bytes(_ b: Int64) -> String {
        guard b > 0 else { return "—" }
        let gb = Double(b) / 1_073_741_824.0
        if gb >= 1 { return decimal(gb) + (isArabic ? " غ.ب." : " GB") }
        let mb = Double(b) / 1_048_576.0
        return decimal(mb) + (isArabic ? " م.ب." : " MB")
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond > 0 else { return "" }
        let mb = bytesPerSecond / 1_048_576.0
        if mb >= 1 { return decimal(mb) + (isArabic ? " م.ب./ث" : " MB/s") }
        let kb = bytesPerSecond / 1024.0
        return decimal(kb) + (isArabic ? " ك.ب./ث" : " KB/s")
    }

    /// one decimal place, digits in the interface's own numeral system
    static func decimal(_ v: Double) -> String {
        let rounded = (v * 10).rounded() / 10
        let whole = Int(rounded)
        let tenth = Int(((rounded - Double(whole)) * 10).rounded())
        var out = plain(whole)
        if tenth > 0 { out += (isArabic ? "\u{066B}" : ".") + plain(tenth) }
        return out
    }

    static func percent(_ p: Double) -> String {
        plain(Int((p * 100).rounded())) + "%"
    }

    static func plain(_ n: Int) -> String {
        let western = String(n)
        guard isArabic else { return western }
        return String(western.map { ch -> Character in
            guard let d = ch.wholeNumberValue, ch.isNumber else { return ch }
            return Array(Loc.arabicIndic)[d]
        })
    }

    static func eta(_ seconds: Int) -> String {
        if seconds < 60 { return plain(max(1, seconds)) + (isArabic ? " ث" : "s") }
        return plain(seconds / 60) + (isArabic ? " د" : "m")
    }
}

/// Two languages, one lookup table. The Arabic string is the key, so the code
/// reads in the language the design was written in.
final class Loc: ObservableObject {
    static let shared = Loc()
    static let overrideKey = "nx.lang"          // "system" | "ar" | "en"

    @Published private(set) var lang: AppLang

    private init() { lang = Loc.resolve() }

    var isRTL: Bool { lang.isRTL }
    var layout: LayoutDirection { isRTL ? .rightToLeft : .leftToRight }

    static func resolve() -> AppLang {
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-nxLang"), i + 1 < args.count,
           let forced = AppLang(rawValue: args[i + 1]) { return forced }
        // First launch with nothing stored opens in English (LTR). After that the
        // language the user picked in settings is what runs.
        let stored = UserDefaults.standard.string(forKey: overrideKey) ?? ""
        if let chosen = AppLang(rawValue: stored) { return chosen }
        return .en
    }

    /// "system" | "ar" | "en"
    func set(mode: String) {
        UserDefaults.standard.set(mode, forKey: Loc.overrideKey)
        let resolved = AppLang(rawValue: mode) ?? .en
        if resolved != lang { lang = resolved }
    }

    var mode: String { UserDefaults.standard.string(forKey: Loc.overrideKey) ?? "system" }

    func en(_ arabic: String) -> String {
        guard lang != .ar else { return arabic }
        if let hit = Translations.tables[lang.rawValue]?[arabic] { return hit }
        return Loc.table[arabic] ?? arabic
    }

    // MARK: - numbers
    static let arabicIndic = "٠١٢٣٤٥٦٧٨٩"

    func compact(_ n: Int) -> String {
        let units: [(Int, String, String)] = [
            (1_000_000_000, " مليار", "B"),
            (1_000_000, " مليون", "M"),
            (1_000, " ألف", "K")
        ]
        for (div, ar, en) in units where n >= div {
            let value = Double(n) / Double(div)
            let number: String
            if value.rounded() == value {
                number = String(Int(value))
            } else if lang == .ar {
                number = String(format: "%.1f", value).map { ch -> String in
                    if let d = ch.wholeNumberValue, ch.isNumber { return String(Array(Loc.arabicIndic)[d]) }
                    if ch == "." { return "\u{066B}" }
                    return String(ch)
                }.joined()
            } else {
                number = String(format: "%.1f", value)
            }
            return lang == .ar ? number + ar : number + en
        }
        return "\(n)"
    }

    /// Short count without the word ("42 ألف"), used by the card meta line.
    func viewsShort(_ n: Int) -> String { compact(n) }

    func views(_ n: Int) -> String {
        isRTL ? compact(n) + " مشاهدة" : compact(n) + (n == 1 ? " view" : " views")
    }

    func subscribers(_ n: Int) -> String {
        isRTL ? compact(n) + " مشترك" : compact(n) + (n == 1 ? " subscriber" : " subscribers")
    }

    func videoCount(_ n: Int) -> String {
        isRTL ? "\(n) فيديو" : "\(n) " + (n == 1 ? "video" : " videos")
    }

    func replies(_ n: Int) -> String {
        isRTL ? "\(n) رد" : "\(n) " + (n == 1 ? "reply" : " replies")
    }

    func serverError(_ code: Int) -> String {
        isRTL ? "السيرفر رجّع \(code)" : "The server returned \(code)"
    }

    func ago(_ ts: Int?) -> String {
        guard let ts = ts, ts > 0 else { return "" }
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: isRTL ? "ar_EG" : "en_US")
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: Date())
    }

    func duration(_ seconds: Int?) -> String {
        guard let s = seconds, s > 0 else { return "" }
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }

    // MARK: - table (Arabic key -> English)
    static let table: [String: String] = [
        "التحميلات": "Downloads",
        "مفيش تحميلات لسه": "No downloads yet",
        "نزّل أي فيديو من شاشة المشاهدة وهتلاقيه هنا، بيشتغل من غير نت.": "Download any video from the watch screen and it shows up here, playing without a connection.",
        "جاري التنزيل": "Downloading",
        "متوقف مؤقتًا": "Paused",
        "بيتم الدمج…": "Finishing…",
        "منزّل": "Downloaded",
        "فشل التنزيل": "Download failed",
        "في الانتظار": "Waiting",
        "مسح كل التحميلات": "Delete all downloads",
        "مفيش صيغة قابلة للتنزيل للفيديو ده": "This video has no downloadable format",
        "مش قادر أكمّل التنزيل، جرّب تاني": "Can't continue the download, try again",
        "مفيش وصف للفناة.": "No description for this channel.",
        "الاشتراك": "Subscribed",
        "امسح البحث": "Clear the search",
        "مصادر بديلة": "Fallback sources",
        "اسأل مواقع تانية لو يوتيوب فشل": "Ask other sites if YouTube fails",
        "بتوصلها كلمة البحث ورقم الفيديو. اقفلها لو مش عايزها.": "They receive your search words and the video id. Turn this off to stop that.",
        "الرابط مش من مصدر موثوق": "That link is not from a trusted source",

        "معرّف غير صالح": "Invalid id",
        "الصوت": "Sound",
        "شغّل الصوت في الخلفية": "Keep audio playing",
        "يفضل شغال لما تخرج من التطبيق": "Keeps playing when you leave the app",

        "شيله من القائمة": "Remove from the list",
        "طلّعه لفوق": "Move it up",

        "ترتيب حسب:": "Sort by:",
        "مفيش قنوات لسه": "No channels yet",
        "افتح أي قناة واشترك فيها، وهتلاقيها هنا.": "Open any channel and subscribe; it shows up here.",
        "وصلت لآخر القائمة": "You have reached the end of the list",
        "الأنسب": "Best match",
        "قائمة تشغيل جديدة": "New playlist",
        "قائمة جديدة": "New list",
        "شيله من المحفوظات": "Remove from saved",
        "أضف لقائمة": "Add to a list",
        "مفيش حاجة محفوظة لسه. اضغط حفظ على أي فيديو وهتلاقيه هنا.": "Nothing saved yet. Tap Save on any video and it appears here.",
        "تشغيل": "Play",
        "إيقاف مؤقت": "Pause",
        "ملء الشاشة": "Full screen",
        "صورة داخل صورة": "Picture in picture",
        "دمج": "Merging",
        "فشل · جرّب": "Failed · retry",
        "جرّب التنزيل تاني": "Try the download again",
        "امسح التنزيل": "Delete the download",
        "الملف اللي نزل مش صالح — جرّب جودة أقل": "The downloaded file is unusable, try a lower quality",
        "السيرفر رفض التنزيل": "The server refused the download",
        "الفيديو ده مفيهوش ترجمة": "This video has no captions",
        "تشغيل الترجمة": "Turn captions on",
        "إيقاف الترجمة": "Turn captions off",
        "ترجمة": "Translate",
        "عربي": "Arabic",
        "أنت": "You",
        // reference-layout screens
        "شورتس": "Shorts",
        "تفسير": "Tafsir",
        "طبخ": "Cooking",
        "مباريات": "Matches",
        "مذاكرة": "Study",
        "خط عربي": "Calligraphy",
        "بودكاست": "Podcasts",
        "استكشاف": "Explore",
        "قنوات": "Channels",
        "ترند": "Trend",
        "تعلّم": "Learning",
        "التاريخ": "Date",
        "النهاردة": "Today",
        "الترتيب": "Sort by",
        "الأكثر مشاهدة": "Most viewed",
        "الأحدث": "Newest",
        "الأقدم": "Oldest",
        "اشترك": "Subscribe",
        "مشترك": "Subscribed",
        "مشاركة": "Share",
        "تنزيل": "Download",
        "حفظ": "Save",
        "محفوظ": "Saved",
        "السيرة": "Biography",
        "المجتمع": "Community",
        "حول": "About",
        "الفيديوهات": "Videos",
        "قوائم التشغيل": "Playlists",
        "في الفيديو ده:": "In this video:",
        "التالي": "Up next",
        "ابحث عن قناة": "Search channel",
        "قائمة التشغيل": "Playlist",
        "تشغيل الكل": "Play all",
        "خلط": "Shuffle",
        "بدون إعلانات": "No ads",
        "المشاهدة": "Watch",
        "القناة": "Channel",
        "في القناة": "In channel",
        "لغة التطبيق": "App language",
        "الواجهة والاتجاه بيتغيّروا فورًا": "The interface and direction switch instantly",
        "الوضع": "Appearance",
        "داكن": "Dark",
        "فاتح": "Light",
        "تلقائي": "Auto",
        "لون التمييز": "Accent colour",
        "حجم النص": "Text size",
        "عادي": "Normal",
        "الجودة الافتراضية": "Default quality",
        "تتغيّر تلقائيًا حسب النت": "Adapts to your connection",
        "التشغيل التلقائي": "Autoplay",
        "يبدأ الفيديو فورًا": "Starts the video right away",
        "أعلى جودة متاحة": "Highest available quality",
        "يفضّل HD لو الشبكة تسمح": "Prefers HD when the network allows",
        "الصوت في الخلفية": "Background audio",
        "تكمل المشاهدة والتطبيق مقفول": "Keeps playing with the app closed",
        "عرض التعليقات": "Show comments",
        "تحت الفيديو": "Below the video",
        "الدولة": "Country",
        "بتحدّد الترندينج": "Sets the trending region",
        "سيرفر Piped خاص": "Custom Piped server",
        "لو عندك رابط سيرفر خاص بيك حطّه هنا وهو هيكون الأول": "If you run your own instance, put its URL here and it will be tried first",
        "الإصدار": "Version",
        "ولا اشتراك مدفوع": "No paid subscription",
        "مفعّل": "On",
        "اتحفظ": "Saved",
        "التنزيل هيجي في التحديث الجاي": "Downloads are coming in a later update",
        "بدون حساب · كل حاجة محفوظة على جهازك": "No account · everything stays on your device",
        "اسم قائمة التشغيل": "Playlist name",
        "إنشاء": "Create",
        "مسح": "Clear",
        "حذف": "Delete",
        "جديد": "New",
        "متابعة المشاهدة": "Continue watching",
        "شوهد مؤخرًا": "Recently watched",
        "بيبدأ من الفيديو 4": "Starts at video 4",
        "بيبدأ من الفيديو 1": "Starts at video 1",
        "تعديل": "Edit",
        "امسح القائمة": "Delete playlist",
        "قائمة خاصة بيك": "Your private playlist",
        "فيزياء — مراجعة ليلة الامتحان": "Physics — night-before revision",
        "دروس الفيزياء — م. كريم · قائمة عامة": "Physics Lessons — Mr. Kareem · public playlist",
        "12 فيديو · 4 س 12 د · محدّثة اليوم": "12 videos · 4h 12m · updated today",
        "أتفرج عليها بعدين": "Watch later",
        "7 فيديو · 2 س 05 د": "7 videos · 2h 05m",
        "دروس الفيزياء — م. كريم": "Physics Lessons — Mr. Kareem",
        // tabs
        "الرئيسية": "Home",
        "الاشتراكات": "Subscriptions",
        "البحث": "Search",
        "المكتبة": "Library",
        "الإعدادات": "Settings",
        // splash / brand
        "يوتيوب بدون إعلانات": "YouTube without the ads",
        // home
        "الكل": "All",
        "موسيقى": "Music",
        "ألعاب": "Gaming",
        "فيزياء": "Physics",
        "تقنية": "Technology",
        "رياضة": "Sports",
        "أخبار": "News",
        "مش قادر أجيب الفيديوهات": "Couldn't load the feed",
        "السيرفرات مش راجعة بفيديوهات دلوقتي. جرّب تحديث.": "The servers aren't returning videos right now. Try refreshing.",
        "كمّل اللي بدأته": "Continue watching",
        // search
        "ابحث في VEXEL": "Search VEXEL",
        "بحث": "Search",
        "فيديوهات": "Videos",
        "قوائم": "Playlists",
        "مباشر": "Live",
        "دوّر على أي حاجة": "Search for anything",
        "فيديوهات، قنوات، قوائم تشغيل — من غير إعلانات": "Videos, channels and playlists — with no ads",
        "مفيش نتايج": "No results",
        "مفيش حاجة بالاسم ده": "Nothing matches that name",
        "مشكلة في الاتصال": "Connection problem",
        // watch
        "مش قادر أشغّل الفيديو": "Couldn't play this video",
        "مش قادر أجيب الفيديو ده": "Couldn't load this video",
        "السيرفرات العامة مش قادرة تجيب الفيديو ده دلوقتي. جرّب فيديو تاني أو افتحه في يوتيوب.":
            "The public servers can't fetch this video right now. Try another video or open it on YouTube.",
        "افتحه في يوتيوب": "Open on YouTube",
        "مشترك ✓": "Subscribed ✓",
        "أكتر": "More",
        "أقل": "Less",
        // channel
        "مش لاقي القناة": "Channel not found",
        "السيرفر مش راجع ببيانات القناة دلوقتي": "The server isn't returning this channel right now",
        "قناة": "Channel",
        "قناة غير موجودة": "Channel not found",
        // subscriptions
        "لسه مشترك في حاجة": "No subscriptions yet",
        "افتح أي قناة واضغط «اشترك» وهتلاقي جديدها هنا.": "Open a channel and tap Subscribe — its new videos show up here.",
        "الجديد على قنواتك": "New from your channels",
        "مش قادر أجيب الجديد": "Couldn't load new videos",
        "مفيش فيديوهات جديدة": "No new videos",
        "اسحب لتحت للتحديث.": "Pull down to refresh.",
        "السيرفر مش راجع بفيديوهات دلوقتي": "The server isn't returning videos right now",
        // library
        "المحفوظات": "Saved",
        "آخر اللي اتفرجت عليه": "Watch history",
        "امسح": "Clear",
        "المكتبة فاضية": "Your library is empty",
        "احفظ أي فيديو أو اعمل قائمة تشغيل وهتلاقيها هنا.": "Save a video or create a playlist and it will show up here.",
        // playlist
        "شغّل الكل": "Play all",
        "القائمة فاضية": "This playlist is empty",
        "من أي فيديو اضغط «حفظ» وبعدين ضيفه لقائمة.": "Tap Save on any video, then add it to a playlist.",
        "القائمة مش موجودة": "Playlist not found",
        // settings
        "التشغيل": "Playback",
        "تشغيل تلقائي للي بعده": "Autoplay next video",
        "المنطقة": "Region",
        "مصر": "Egypt",
        "السعودية": "Saudi Arabia",
        "الإمارات": "United Arab Emirates",
        "المغرب": "Morocco",
        "أمريكا": "United States",
        "السيرفر": "Server",
        "السيرفرات العامة بتتعب أحيانًا. لو عندك رابط سيرفر Piped خاص بيك حطّه هنا وهو هيكون الأول.":
            "Public servers get busy. If you run your own Piped instance, put its URL here and it will be tried first.",
        "عن التطبيق": "About",
        "الاسم": "Name",
        "المصادر": "Sources",
        "VEXEL مشروع شخصي لتشغيل يوتيوب من غير إعلانات. مش تابع لـ YouTube ولا Google. المحتوى ملك أصحابه.":
            "VEXEL is a personal project for watching YouTube without ads. It is not affiliated with YouTube or Google. All content belongs to its owners.",
        "اللغة": "Language",
        "مفيش وصف للفيديو ده.": "No description for this video.",
        "مفيش فيديوهات هنا": "Nothing here yet",
        "جرّب قسم تاني أو اسحب لتحت للتحديث.": "Try another category or pull down to refresh.",
        "عنوان غير صالح": "Invalid address",
        "مش قادر أجهّز الطلب": "Couldn't build the request",
        "رد غير متوقع من يوتيوب": "YouTube sent an unexpected answer",
        "الفيديو ده مش متاح": "This video isn't available",
        "التعليقات": "Comments",
        "لون التطبيق": "App colour",
        "بيتغيّر في كل حاجة على طول": "Changes everywhere instantly",
        "حسابي على جت هب": "My GitHub",
        "VEXEL مشغّل يوتيوب خفيف وسريع، من غير إعلانات ومن غير تسجيل دخول. بتتفرج على اللي بتحبه، وكل حاجة بتفضل على جهازك — مفيش حساب ولا بيانات بتروح لأي حد.": "VEXEL is a light, fast YouTube player with no ads and no sign-in. You watch what you like and everything stays on your device: no account, and nothing sent anywhere.",
        "بدون إعلانات · بدون حساب": "No ads · no account",
        "بدون إعلانات · بدون حساب · على جهازك": "No ads · no account · on your device",
        "تغيير": "Change",
        "نبذة قصيرة": "A short note",
        // shared
        "جرّب تاني": "Try again",
        "بنجيب البيانات…": "Loading…",
        "بدون عنوان": "Untitled",
        "مشاهدة": "views",
        // errors
        "مفيش سيرفر متاح دلوقتي. جرّب تاني بعد شوية.": "No server is available right now. Try again in a moment.",
        "الفيديو ده مش راضي يتجاب من السيرفرات العامة. جرّبه في يوتيوب.": "The public servers can't fetch this video. Try it on YouTube.",
        "السيرفر رافض الطلب (حماية يوتيوب). جرّب سيرفر تاني من الإعدادات.": "The server refused the request (YouTube protection). Try another server in Settings.",
        "رد غير معروف من السيرفر": "Unexpected response from the server",
        "البيانات وصلت بشكل غير متوقع": "The data arrived in an unexpected shape",
        "YouTube مباشر": "YouTube direct",
        "إلغاء": "Cancel",
        "اختيار الجودة": "Pick a quality",
        "اختر الجودة · الحجم تقريبي": "Pick a quality · size is approximate",
        "اختار الجودة · الحجم تقريبي": "Pick a quality · size is approximate",
        "تنزيل الفيديو": "Download video",
        "ملف واحد · أسرع تنزيل": "Single file · fastest download",
        "صورة + صوت · تنزيل ودمج": "Video + audio · download and merge",
        "القنوات": "Channels",
        "المباشر": "Live",
        "الاتصال اتقطع — جرّب تنزيله تاني من شاشة المشاهدة": "The connection dropped — try downloading it again from the watch screen",
        "تفسير سورة الكهف": "Surah Al-Kahf tafsir",
        "فيزياء حديثة": "Modern physics",
        "مراجعة تفاضل": "Calculus revision",
        "لابتوب برمجة": "Programming laptop",
        "يوتيوب مباشر": "YouTube direct",
        "الجودة": "Quality",
        "اختر الجودة": "Pick a quality",
        "الحجم": "Size",
    ]
}

/// Translate an Arabic UI string for the current language.
/// Named TR (not T) so it never collides with a generic parameter.
func TR(_ arabic: String) -> String { Loc.shared.en(arabic) }
