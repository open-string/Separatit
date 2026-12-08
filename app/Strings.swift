import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"
    case spanish = "es"
    case french = "fr"
    case german = "de"

    static let key = "language"

    static var saved: AppLanguage {
        UserDefaults.standard.string(forKey: key).flatMap(AppLanguage.init) ?? .english
    }

    var id: Self { self }

    /// Each language in its own words, so it can be found from any other.
    var name: String {
        switch self {
        case .english: "English"
        case .simplifiedChinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        case .japanese: "日本語"
        case .korean: "한국어"
        case .spanish: "Español"
        case .french: "Français"
        case .german: "Deutsch"
        }
    }

    var strings: Strings {
        switch self {
        case .english: .english
        case .simplifiedChinese: .simplifiedChinese
        case .traditionalChinese: .traditionalChinese
        case .japanese: .japanese
        case .korean: .korean
        case .spanish: .spanish
        case .french: .french
        case .german: .german
        }
    }

    func practiceText(_ key: String) -> String {
        let resources = Bundle.main.url(forResource: rawValue, withExtension: "lproj")
        return resources.flatMap(Bundle.init(url:))?.localizedString(forKey: key, value: nil, table: "Practice") ?? key
    }

    /// The standard menus come from macOS, which reads this list once at launch.
    func applyToSystemMenus() {
        UserDefaults.standard.set([rawValue], forKey: "AppleLanguages")
    }
}

/// Everything the app says. Every language must fill in every field, or the build fails.
struct Strings {
    let systemAudio: String
    let noApps: String
    let source: String
    let chooseSource: String
    let start: String
    let startHelp: String
    let stop: String
    let stopHelp: String
    let reset: String
    let resetHelp: String
    let sliderHelp: String
    let openPermissions: String

    let status: (String) -> String
    let stopped: String
    let connecting: String
    let waiting: String
    let separating: String
    let latency: (Int) -> String

    let vocals: String
    let bass: String
    let drums: String
    let other: String
    let volume: (String) -> String
    let mute: (String) -> String
    let unmute: (String) -> String

    let defaultOutput: String
    let outputHelp: String
    let output: (String) -> String

    let mixMenu: String
    let settings: String
    let appearance: String
    let systemAppearance: String
    let light: String
    let dark: String
    let showInMenuBar: String
    let menuBarNote: String
    let openMixer: String
    let quit: String
    let language: String
    let languageNote: String
    let performance: String
    let lowLatency: String
    let standardTier: String
    let powerSaving: String
    let lightweightTier: String
    let aboutMilliseconds: (Int) -> String
    let performanceNote: String

    let noOutput: String
    let sourceLost: String
    let interrupted: String
    let noAudio: String
    let noFeedbackGuard: String
    let noChannels: String
    let unsupportedRate: String
    let unsupportedFormat: String
    let missingModel: String
    let modelFailed: String
    let createCaptureFailed: String
    let connectOutputFailed: String
    let connectCaptureFailed: String
    let prepareFailed: String
    let startFailed: String
    let allowRecording: String
    let checkOutput: String
    let sentenceSpace: String

    func name(_ stem: Stem) -> String {
        switch stem {
        case .vocals: vocals
        case .bass: bass
        case .drums: drums
        case .other: other
        }
    }

    func name(_ tier: SeparationTier) -> String {
        switch tier {
        case .lowLatency: lowLatency
        case .standard: standardTier
        case .powerSaving: powerSaving
        #if os(macOS)
        case .lightweight: lightweightTier
        #endif
        }
    }

    func name(_ appearance: AppAppearance) -> String {
        switch appearance {
        case .system: systemAppearance
        case .light: light
        case .dark: dark
        }
    }

    func message(_ error: RouteError) -> String {
        switch error {
        case .noOutput: noOutput
        case .sourceLost: sourceLost
        case .interrupted: interrupted
        case .noAudio: noAudio
        case .noFeedbackGuard: noFeedbackGuard
        case .afcUnavailable: AppLanguage.saved.practiceText("afc.failed")
        case .noChannels: noChannels
        case .unsupportedRate: unsupportedRate
        case .unsupportedFormat: unsupportedFormat
        case .missingModel: missingModel
        case .modelFailed: modelFailed
        case .midiInput: AppLanguage.saved.practiceText("midiFailed")
        case .virtualOutput: AppLanguage.saved.practiceText("virtualFailed")
        case .systemAudioUnavailable: AppLanguage.saved.practiceText("systemAudioUnavailable")
        case .systemOutputChanged: AppLanguage.saved.practiceText("systemOutputChanged")
        case .coreAudio(let step, let permission):
            failure(step) + sentenceSpace + (permission ? allowRecording : checkOutput)
        }
    }

    private func failure(_ step: RouteError.Step) -> String {
        switch step {
        case .createCapture: createCaptureFailed
        case .connectOutput: connectOutputFailed
        case .connectCapture: connectCaptureFailed
        case .prepareProcessing: prepareFailed
        case .startProcessing: startFailed
        }
    }
}

extension Strings {
    static let english = Strings(
        systemAudio: "System Audio",
        noApps: "Apps you open will appear here",
        source: "Source",
        chooseSource: "Choose an audio source",
        start: "Start Separating",
        startHelp: "Separate the selected source",
        stop: "Stop Separating",
        stopHelp: "Stop and restore the original sound",
        reset: "Reset Mix",
        resetHelp: "Set every volume to 100% and unmute all tracks",
        sliderHelp: "Double-click to return to 100%",
        openPermissions: "Open recording permission settings",
        status: { "Status: \($0)" },
        stopped: "Stopped",
        connecting: "Connecting",
        waiting: "Waiting for sound. Play the selected source.",
        separating: "Separating",
        latency: { "The model adds about \($0) ms of latency" },
        vocals: "Vocals", bass: "Bass", drums: "Drums", other: "Other",
        volume: { "\($0) volume" },
        mute: { "Mute \($0)" },
        unmute: { "Unmute \($0)" },
        defaultOutput: "System default output",
        outputHelp: "Current output device",
        output: { "Output: \($0)" },
        mixMenu: "Mix",
        settings: "Settings",
        appearance: "Appearance", systemAppearance: "System", light: "Light", dark: "Dark",
        showInMenuBar: "Show in menu bar",
        menuBarNote: "Close the window to keep Separatit in the menu bar. The green dot shows when separation is running.",
        openMixer: "Open Separatit", quit: "Quit Separatit",
        language: "Language",
        languageNote: "macOS menus change the next time you open Separatit.",
        performance: "Performance", lowLatency: "Low Latency", standardTier: "Standard", powerSaving: "Power Saving", lightweightTier: "Lightweight",
        aboutMilliseconds: { "about \($0) ms" },
        performanceNote: "Power Saving leaves more room for brief spikes in system load. Low Latency uses more GPU and CPU. Separation restarts briefly when you change this.",
        noOutput: "No system output found. Connect speakers or headphones and try again.",
        sourceLost: "The audio source disconnected. Play it again or choose another source.",
        interrupted: "Separation was interrupted. Start it again.",
        noAudio: "No system audio received. Check the recording permission and output device, then try again.",
        noFeedbackGuard: "Couldn’t set up system audio without feedback. Try again.",
        noChannels: "No audio channels received. Check the system audio recording permission and the output device.",
        unsupportedRate: "This output device’s sample rate isn’t supported.",
        unsupportedFormat: "This output’s audio format isn’t supported.",
        missingModel: "The separation model is missing. Reinstall Separatit.",
        modelFailed: "Couldn’t load the separation model. Reopen Separatit.",
        createCaptureFailed: "Couldn’t create the audio capture.",
        connectOutputFailed: "Couldn’t connect to the system output.",
        connectCaptureFailed: "Couldn’t connect the audio capture.",
        prepareFailed: "Couldn’t prepare audio processing.",
        startFailed: "Couldn’t start audio processing.",
        allowRecording: "Allow system audio recording, then try again.",
        checkOutput: "Check the output device, then try again.",
        sentenceSpace: " "
    )

    static let simplifiedChinese = Strings(
        systemAudio: "系统音频",
        noApps: "打开应用后，应用会出现在这里",
        source: "音源",
        chooseSource: "选择音源",
        start: "开始分离",
        startHelp: "分离所选音源",
        stop: "停止分离",
        stopHelp: "停止分离并恢复原声",
        reset: "重置混音",
        resetHelp: "将所有音量恢复到 100%，并取消静音",
        sliderHelp: "双击恢复到 100%",
        openPermissions: "打开录制权限设置",
        status: { "状态：\($0)" },
        stopped: "已停止",
        connecting: "正在连接",
        waiting: "等待声音，请播放所选音源",
        separating: "分离中",
        latency: { "模型处理延迟约 \($0) 毫秒" },
        vocals: "人声", bass: "贝斯", drums: "鼓", other: "其他乐器",
        volume: { "\($0)音量" },
        mute: { "静音\($0)" },
        unmute: { "取消静音\($0)" },
        defaultOutput: "系统默认输出",
        outputHelp: "当前输出设备",
        output: { "输出到 \($0)" },
        mixMenu: "混音",
        settings: "设置",
        appearance: "外观", systemAppearance: "跟随系统", light: "浅色", dark: "深色",
        showInMenuBar: "在菜单栏中显示",
        menuBarNote: "关闭窗口后可从菜单栏重新打开。图标上的绿点表示分离引擎正在运行。",
        openMixer: "打开 Separatit", quit: "退出 Separatit",
        language: "语言",
        languageNote: "macOS 自带菜单会在下次打开 Separatit 时切换。",
        performance: "性能", lowLatency: "低延迟", standardTier: "标准", powerSaving: "省电", lightweightTier: "轻量",
        aboutMilliseconds: { "约 \($0) 毫秒" },
        performanceNote: "省电模式会保留更多缓冲，以应对短时的系统负载波动。低延迟模式占用更多 GPU 和 CPU。更改后，分离会短暂重新开始。",
        noOutput: "找不到系统输出。请连接扬声器或耳机后重试。",
        sourceLost: "音源已断开。请重新播放该应用，或选择其他音源。",
        interrupted: "分离中断，请重新开始。",
        noAudio: "未收到系统音频。请检查录制权限和输出设备后重试。",
        noFeedbackGuard: "无法建立安全的系统音频回路，请重试。",
        noChannels: "没有收到音频通道。请检查系统音频录制权限及当前输出设备。",
        unsupportedRate: "当前输出设备的采样率不可用。",
        unsupportedFormat: "当前系统输出的音频格式不可用。",
        missingModel: "找不到分离模型，请重新安装 Separatit。",
        modelFailed: "无法载入分离模型，请重新打开 Separatit。",
        createCaptureFailed: "建立音频捕获失败。",
        connectOutputFailed: "连接系统输出失败。",
        connectCaptureFailed: "连接音频捕获失败。",
        prepareFailed: "准备音频处理失败。",
        startFailed: "启动音频处理失败。",
        allowRecording: "请允许系统音频录制后重试。",
        checkOutput: "请检查当前输出设备后重试。",
        sentenceSpace: ""
    )

    static let traditionalChinese = Strings(
        systemAudio: "系統音訊",
        noApps: "打開 App 後，App 會顯示在這裡",
        source: "音源",
        chooseSource: "選擇音源",
        start: "開始分離",
        startHelp: "分離所選音源",
        stop: "停止分離",
        stopHelp: "停止分離並恢復原聲",
        reset: "重置混音",
        resetHelp: "將所有音量恢復為 100%，並取消靜音",
        sliderHelp: "按兩下即可恢復為 100%",
        openPermissions: "打開錄製權限設定",
        status: { "狀態：\($0)" },
        stopped: "已停止",
        connecting: "正在連接",
        waiting: "等待聲音，請播放所選音源",
        separating: "分離中",
        latency: { "模型處理延遲約 \($0) 毫秒" },
        vocals: "人聲", bass: "貝斯", drums: "鼓", other: "其他樂器",
        volume: { "\($0)音量" },
        mute: { "將\($0)靜音" },
        unmute: { "取消\($0)靜音" },
        defaultOutput: "系統預設輸出",
        outputHelp: "目前的輸出裝置",
        output: { "輸出至 \($0)" },
        mixMenu: "混音",
        settings: "設定",
        appearance: "外觀", systemAppearance: "跟隨系統", light: "淺色", dark: "深色",
        showInMenuBar: "在選單列中顯示",
        menuBarNote: "關閉視窗後可從選單列重新開啟。圖像上的綠點表示分離引擎正在執行。",
        openMixer: "打開 Separatit", quit: "結束 Separatit",
        language: "語言",
        languageNote: "macOS 內建選單會在下次打開 Separatit 時切換。",
        performance: "效能", lowLatency: "低延遲", standardTier: "標準", powerSaving: "省電", lightweightTier: "輕量",
        aboutMilliseconds: { "約 \($0) 毫秒" },
        performanceNote: "省電模式會保留更多緩衝，以因應短暫的系統負載波動。低延遲模式會使用更多 GPU 和 CPU。變更後，分離會短暫重新開始。",
        noOutput: "找不到系統輸出。請連接喇叭或耳機後再試一次。",
        sourceLost: "音源已中斷連線。請重新播放該 App，或選擇其他音源。",
        interrupted: "分離中斷，請重新開始。",
        noAudio: "未收到系統音訊。請檢查錄製權限和輸出裝置後再試一次。",
        noFeedbackGuard: "無法建立安全的系統音訊迴路，請再試一次。",
        noChannels: "沒有收到音訊聲道。請檢查系統音訊錄製權限和目前的輸出裝置。",
        unsupportedRate: "不支援目前輸出裝置的取樣率。",
        unsupportedFormat: "不支援目前系統輸出的音訊格式。",
        missingModel: "找不到分離模型，請重新安裝 Separatit。",
        modelFailed: "無法載入分離模型，請重新打開 Separatit。",
        createCaptureFailed: "無法建立音訊擷取。",
        connectOutputFailed: "無法連接系統輸出。",
        connectCaptureFailed: "無法連接音訊擷取。",
        prepareFailed: "無法準備音訊處理。",
        startFailed: "無法啟動音訊處理。",
        allowRecording: "請允許錄製系統音訊後再試一次。",
        checkOutput: "請檢查目前的輸出裝置後再試一次。",
        sentenceSpace: ""
    )

    static let japanese = Strings(
        systemAudio: "システムオーディオ",
        noApps: "開いたアプリがここに表示されます",
        source: "音源",
        chooseSource: "音源を選択",
        start: "分離を開始",
        startHelp: "選択した音源を分離します",
        stop: "分離を停止",
        stopHelp: "分離を停止して元の音に戻します",
        reset: "ミックスをリセット",
        resetHelp: "すべての音量を100%に戻し、ミュートを解除します",
        sliderHelp: "ダブルクリックで100%に戻します",
        openPermissions: "録音の許可設定を開く",
        status: { "状態：\($0)" },
        stopped: "停止中",
        connecting: "接続中",
        waiting: "音声を待っています。選択した音源を再生してください。",
        separating: "分離中",
        latency: { "モデルの処理による遅延は約\($0)ミリ秒です" },
        vocals: "ボーカル", bass: "ベース", drums: "ドラム", other: "その他",
        volume: { "\($0)の音量" },
        mute: { "\($0)をミュート" },
        unmute: { "\($0)のミュートを解除" },
        defaultOutput: "システムのデフォルト出力",
        outputHelp: "現在の出力デバイス",
        output: { "出力先：\($0)" },
        mixMenu: "ミックス",
        settings: "設定",
        appearance: "外観", systemAppearance: "システム", light: "ライト", dark: "ダーク",
        showInMenuBar: "メニューバーに表示",
        menuBarNote: "ウインドウを閉じてもメニューバーから開き直せます。緑の点は分離エンジンが動作中であることを示します。",
        openMixer: "Separatitを開く", quit: "Separatitを終了",
        language: "言語",
        languageNote: "macOS標準のメニューは、次にSeparatitを開いたときに切り替わります。",
        performance: "パフォーマンス", lowLatency: "低遅延", standardTier: "標準", powerSaving: "省電力", lightweightTier: "軽量",
        aboutMilliseconds: { "約\($0)ミリ秒" },
        performanceNote: "省電力モードは一時的な負荷の増加に備えてバッファを多めに取ります。低遅延モードでは GPU と CPU の負荷が増えます。変更すると、分離がいったん再開されます。",
        noOutput: "システムの出力が見つかりません。スピーカーまたはヘッドフォンを接続して、もう一度お試しください。",
        sourceLost: "音源との接続が切れました。もう一度再生するか、別の音源を選択してください。",
        interrupted: "分離が中断されました。もう一度開始してください。",
        noAudio: "システムオーディオを受信できません。録音の許可と出力デバイスを確認して、もう一度お試しください。",
        noFeedbackGuard: "ハウリングを防ぐシステムオーディオの経路を準備できませんでした。もう一度お試しください。",
        noChannels: "オーディオチャンネルを受信できません。システムオーディオ録音の許可と出力デバイスを確認してください。",
        unsupportedRate: "この出力デバイスのサンプルレートには対応していません。",
        unsupportedFormat: "この出力のオーディオ形式には対応していません。",
        missingModel: "分離モデルが見つかりません。Separatitを再インストールしてください。",
        modelFailed: "分離モデルを読み込めませんでした。Separatitを開き直してください。",
        createCaptureFailed: "オーディオキャプチャを作成できませんでした。",
        connectOutputFailed: "システムの出力に接続できませんでした。",
        connectCaptureFailed: "オーディオキャプチャを接続できませんでした。",
        prepareFailed: "オーディオ処理を準備できませんでした。",
        startFailed: "オーディオ処理を開始できませんでした。",
        allowRecording: "システムオーディオの録音を許可して、もう一度お試しください。",
        checkOutput: "出力デバイスを確認して、もう一度お試しください。",
        sentenceSpace: ""
    )

    static let korean = Strings(
        systemAudio: "시스템 오디오",
        noApps: "앱을 열면 여기에 표시됩니다",
        source: "음원",
        chooseSource: "음원 선택",
        start: "분리 시작",
        startHelp: "선택한 음원을 분리합니다",
        stop: "분리 중지",
        stopHelp: "분리를 중지하고 원래 소리로 되돌립니다",
        reset: "믹스 재설정",
        resetHelp: "모든 음량을 100%로 되돌리고 음소거를 해제합니다",
        sliderHelp: "두 번 클릭하면 100%로 돌아갑니다",
        openPermissions: "녹음 권한 설정 열기",
        status: { "상태: \($0)" },
        stopped: "중지됨",
        connecting: "연결 중",
        waiting: "소리를 기다리는 중입니다. 선택한 음원을 재생하세요.",
        separating: "분리 중",
        latency: { "모델 처리 지연 시간은 약 \($0)ms입니다" },
        // "기타" also means guitar, so the fourth stem avoids it.
        vocals: "보컬", bass: "베이스", drums: "드럼", other: "그 외",
        volume: { "\($0) 음량" },
        mute: { "\($0) 음소거" },
        unmute: { "\($0) 음소거 해제" },
        defaultOutput: "시스템 기본 출력",
        outputHelp: "현재 출력 기기",
        output: { "출력: \($0)" },
        mixMenu: "믹스",
        settings: "설정",
        appearance: "화면 모드", systemAppearance: "시스템", light: "라이트", dark: "다크",
        showInMenuBar: "메뉴 막대에 표시",
        menuBarNote: "윈도우를 닫으면 메뉴 막대에서 다시 열 수 있습니다. 초록색 점은 분리 엔진이 실행 중임을 나타냅니다.",
        openMixer: "Separatit 열기", quit: "Separatit 종료",
        language: "언어",
        languageNote: "macOS 기본 메뉴는 다음에 Separatit를 열 때 바뀝니다.",
        performance: "성능", lowLatency: "낮은 지연", standardTier: "표준", powerSaving: "절전", lightweightTier: "가벼운 분리",
        aboutMilliseconds: { "약 \($0)ms" },
        performanceNote: "절전 모드는 일시적인 시스템 부하 증가에 대비해 버퍼를 더 확보합니다. 낮은 지연 모드는 GPU와 CPU를 더 많이 사용합니다. 변경하면 분리가 잠시 다시 시작됩니다.",
        noOutput: "시스템 출력을 찾을 수 없습니다. 스피커나 헤드폰을 연결한 후 다시 시도하세요.",
        sourceLost: "음원 연결이 끊어졌습니다. 다시 재생하거나 다른 음원을 선택하세요.",
        interrupted: "분리가 중단되었습니다. 다시 시작하세요.",
        noAudio: "시스템 오디오가 수신되지 않습니다. 녹음 권한과 출력 기기를 확인한 후 다시 시도하세요.",
        noFeedbackGuard: "피드백 없는 시스템 오디오 경로를 만들 수 없습니다. 다시 시도하세요.",
        noChannels: "오디오 채널이 수신되지 않습니다. 시스템 오디오 녹음 권한과 출력 기기를 확인하세요.",
        unsupportedRate: "이 출력 기기의 샘플 레이트는 지원되지 않습니다.",
        unsupportedFormat: "이 출력의 오디오 형식은 지원되지 않습니다.",
        missingModel: "분리 모델을 찾을 수 없습니다. Separatit를 다시 설치하세요.",
        modelFailed: "분리 모델을 불러올 수 없습니다. Separatit를 다시 여세요.",
        createCaptureFailed: "오디오 캡처를 만들 수 없습니다.",
        connectOutputFailed: "시스템 출력에 연결할 수 없습니다.",
        connectCaptureFailed: "오디오 캡처를 연결할 수 없습니다.",
        prepareFailed: "오디오 처리를 준비할 수 없습니다.",
        startFailed: "오디오 처리를 시작할 수 없습니다.",
        allowRecording: "시스템 오디오 녹음을 허용한 후 다시 시도하세요.",
        checkOutput: "출력 기기를 확인한 후 다시 시도하세요.",
        sentenceSpace: " "
    )

    static let spanish = Strings(
        systemAudio: "Audio del sistema",
        noApps: "Las apps que abras aparecerán aquí",
        source: "Fuente de audio",
        chooseSource: "Elegir una fuente de audio",
        start: "Iniciar separación",
        startHelp: "Separar la fuente seleccionada",
        stop: "Detener separación",
        stopHelp: "Detener y restaurar el sonido original",
        reset: "Restablecer mezcla",
        resetHelp: "Poner todos los volúmenes al 100 % y activar el sonido de todas las pistas",
        sliderHelp: "Haz doble clic para volver al 100 %",
        openPermissions: "Abrir los permisos de grabación",
        status: { "Estado: \($0)" },
        stopped: "Detenido",
        connecting: "Conectando",
        waiting: "Esperando sonido. Reproduce la fuente seleccionada.",
        separating: "Separando",
        latency: { "El modelo añade unos \($0) ms de latencia" },
        vocals: "Voces", bass: "Bajo", drums: "Batería", other: "Otros",
        volume: { "Volumen: \($0)" },
        mute: { "Silenciar: \($0)" },
        unmute: { "Activar sonido: \($0)" },
        defaultOutput: "Salida predeterminada del sistema",
        outputHelp: "Dispositivo de salida actual",
        output: { "Salida: \($0)" },
        mixMenu: "Mezcla",
        settings: "Ajustes",
        appearance: "Apariencia", systemAppearance: "Sistema", light: "Claro", dark: "Oscuro",
        showInMenuBar: "Mostrar en la barra de menús",
        menuBarNote: "Puedes volver a abrir la ventana desde la barra de menús. Un punto verde indica que la separación está activa.",
        openMixer: "Abrir Separatit", quit: "Salir de Separatit",
        language: "Idioma",
        languageNote: "Los menús de macOS cambiarán la próxima vez que abras Separatit.",
        performance: "Rendimiento", lowLatency: "Baja latencia", standardTier: "Estándar", powerSaving: "Ahorro de energía", lightweightTier: "Ligero",
        aboutMilliseconds: { "unos \($0) ms" },
        performanceNote: "Ahorro de energía deja más margen para picos breves de carga. Baja latencia usa más GPU y CPU. La separación se reinicia brevemente al cambiar este ajuste.",
        noOutput: "No se encontró ninguna salida. Conecta unos altavoces o auriculares y vuelve a intentarlo.",
        sourceLost: "La fuente de audio se desconectó. Vuelve a reproducirla o elige otra.",
        interrupted: "La separación se interrumpió. Vuelve a iniciarla.",
        noAudio: "No se recibe audio del sistema. Revisa el permiso de grabación y el dispositivo de salida, y vuelve a intentarlo.",
        noFeedbackGuard: "No se pudo configurar el audio del sistema sin realimentación. Vuelve a intentarlo.",
        noChannels: "No se reciben canales de audio. Revisa el permiso de grabación del audio del sistema y el dispositivo de salida.",
        unsupportedRate: "La frecuencia de muestreo de este dispositivo de salida no es compatible.",
        unsupportedFormat: "El formato de audio de esta salida no es compatible.",
        missingModel: "Falta el modelo de separación. Vuelve a instalar Separatit.",
        modelFailed: "No se pudo cargar el modelo de separación. Vuelve a abrir Separatit.",
        createCaptureFailed: "No se pudo crear la captura de audio.",
        connectOutputFailed: "No se pudo conectar con la salida del sistema.",
        connectCaptureFailed: "No se pudo conectar la captura de audio.",
        prepareFailed: "No se pudo preparar el procesamiento de audio.",
        startFailed: "No se pudo iniciar el procesamiento de audio.",
        allowRecording: "Permite la grabación del audio del sistema y vuelve a intentarlo.",
        checkOutput: "Revisa el dispositivo de salida y vuelve a intentarlo.",
        sentenceSpace: " "
    )

    static let french = Strings(
        systemAudio: "Audio du système",
        noApps: "Les apps que vous ouvrez apparaîtront ici",
        source: "Source audio",
        chooseSource: "Choisir une source audio",
        start: "Démarrer la séparation",
        startHelp: "Séparer la source sélectionnée",
        stop: "Arrêter la séparation",
        stopHelp: "Arrêter et rétablir le son d’origine",
        reset: "Réinitialiser le mixage",
        resetHelp: "Remettre tous les volumes à 100 % et réactiver le son de toutes les pistes",
        sliderHelp: "Double-cliquez pour revenir à 100 %",
        openPermissions: "Ouvrir les autorisations d’enregistrement",
        status: { "État : \($0)" },
        stopped: "Arrêté",
        connecting: "Connexion",
        waiting: "En attente de son. Lancez la lecture de la source sélectionnée.",
        separating: "Séparation en cours",
        latency: { "Le modèle ajoute environ \($0) ms de latence" },
        vocals: "Voix", bass: "Basse", drums: "Batterie", other: "Autres",
        volume: { "Volume : \($0)" },
        mute: { "Couper le son : \($0)" },
        unmute: { "Réactiver le son : \($0)" },
        defaultOutput: "Sortie par défaut du système",
        outputHelp: "Périphérique de sortie actuel",
        output: { "Sortie : \($0)" },
        mixMenu: "Mixage",
        settings: "Réglages",
        appearance: "Apparence", systemAppearance: "Système", light: "Clair", dark: "Sombre",
        showInMenuBar: "Afficher dans la barre des menus",
        menuBarNote: "Vous pouvez rouvrir la fenêtre depuis la barre des menus. Un point vert indique que la séparation est active.",
        openMixer: "Ouvrir Separatit", quit: "Quitter Separatit",
        language: "Langue",
        languageNote: "Les menus de macOS changeront à la prochaine ouverture de Separatit.",
        performance: "Performances", lowLatency: "Faible latence", standardTier: "Standard", powerSaving: "Économie d’énergie", lightweightTier: "Léger",
        aboutMilliseconds: { "environ \($0) ms" },
        performanceNote: "Économie d’énergie laisse davantage de marge lors de brefs pics de charge. Faible latence sollicite davantage le GPU et le processeur. La séparation redémarre brièvement après ce changement.",
        noOutput: "Aucune sortie détectée. Connectez des haut-parleurs ou un casque, puis réessayez.",
        sourceLost: "La source audio s’est déconnectée. Relancez sa lecture ou choisissez-en une autre.",
        interrupted: "La séparation a été interrompue. Relancez-la.",
        noAudio: "Aucun son du système n’est reçu. Vérifiez l’autorisation d’enregistrement et le périphérique de sortie, puis réessayez.",
        noFeedbackGuard: "Impossible de configurer l’audio du système sans effet Larsen. Réessayez.",
        noChannels: "Aucun canal audio n’est reçu. Vérifiez l’autorisation d’enregistrer l’audio du système et le périphérique de sortie.",
        unsupportedRate: "La fréquence d’échantillonnage de ce périphérique n’est pas prise en charge.",
        unsupportedFormat: "Le format audio de cette sortie n’est pas pris en charge.",
        missingModel: "Le modèle de séparation est introuvable. Réinstallez Separatit.",
        modelFailed: "Impossible de charger le modèle de séparation. Rouvrez Separatit.",
        createCaptureFailed: "Impossible de créer la capture audio.",
        connectOutputFailed: "Impossible de se connecter à la sortie du système.",
        connectCaptureFailed: "Impossible de connecter la capture audio.",
        prepareFailed: "Impossible de préparer le traitement audio.",
        startFailed: "Impossible de démarrer le traitement audio.",
        allowRecording: "Autorisez l’enregistrement de l’audio du système, puis réessayez.",
        checkOutput: "Vérifiez le périphérique de sortie, puis réessayez.",
        sentenceSpace: " "
    )

    static let german = Strings(
        systemAudio: "Systemaudio",
        noApps: "Geöffnete Apps werden hier angezeigt",
        source: "Audioquelle",
        chooseSource: "Audioquelle auswählen",
        start: "Trennung starten",
        startHelp: "Ausgewählte Quelle trennen",
        stop: "Trennung stoppen",
        stopHelp: "Stoppen und Originalton wiederherstellen",
        reset: "Mix zurücksetzen",
        resetHelp: "Alle Lautstärken auf 100 % setzen und alle Stummschaltungen aufheben",
        sliderHelp: "Doppelklicken, um zu 100 % zurückzukehren",
        openPermissions: "Aufnahmeberechtigungen öffnen",
        status: { "Status: \($0)" },
        stopped: "Gestoppt",
        connecting: "Verbindung wird hergestellt",
        waiting: "Warten auf Ton. Spiele die ausgewählte Quelle ab.",
        separating: "Trennung läuft",
        latency: { "Das Modell verursacht etwa \($0) ms Latenz" },
        vocals: "Gesang", bass: "Bass", drums: "Schlagzeug", other: "Andere",
        volume: { "Lautstärke: \($0)" },
        mute: { "Stummschalten: \($0)" },
        unmute: { "Stummschaltung aufheben: \($0)" },
        defaultOutput: "Standardausgabe des Systems",
        outputHelp: "Aktuelles Ausgabegerät",
        output: { "Ausgabe: \($0)" },
        mixMenu: "Mix",
        settings: "Einstellungen",
        appearance: "Erscheinungsbild", systemAppearance: "System", light: "Hell", dark: "Dunkel",
        showInMenuBar: "In der Menüleiste anzeigen",
        menuBarNote: "Nach dem Schließen kannst du das Fenster über die Menüleiste wieder öffnen. Ein grüner Punkt zeigt an, dass die Trennung läuft.",
        openMixer: "Separatit öffnen", quit: "Separatit beenden",
        language: "Sprache",
        languageNote: "Die macOS-Menüs ändern sich, wenn du Separatit das nächste Mal öffnest.",
        performance: "Leistung", lowLatency: "Niedrige Latenz", standardTier: "Standard", powerSaving: "Energie sparen", lightweightTier: "Leichtgewichtig",
        aboutMilliseconds: { "etwa \($0) ms" },
        performanceNote: "Energiesparen bietet mehr Puffer für kurze Lastspitzen. Niedrige Latenz beansprucht GPU und CPU stärker. Beim Ändern wird die Trennung kurz neu gestartet.",
        noOutput: "Keine Systemausgabe gefunden. Schließe Lautsprecher oder Kopfhörer an und versuche es erneut.",
        sourceLost: "Die Verbindung zur Audioquelle wurde getrennt. Spiele sie erneut ab oder wähle eine andere.",
        interrupted: "Die Trennung wurde unterbrochen. Starte sie erneut.",
        noAudio: "Es kommt kein Systemaudio an. Prüfe die Aufnahmeberechtigung und das Ausgabegerät und versuche es erneut.",
        noFeedbackGuard: "Systemaudio konnte nicht rückkopplungsfrei eingerichtet werden. Versuche es erneut.",
        noChannels: "Es kommen keine Audiokanäle an. Prüfe die Berechtigung zum Aufnehmen von Systemaudio und das Ausgabegerät.",
        unsupportedRate: "Die Abtastrate dieses Ausgabegeräts wird nicht unterstützt.",
        unsupportedFormat: "Das Audioformat dieser Ausgabe wird nicht unterstützt.",
        missingModel: "Das Trennungsmodell fehlt. Installiere Separatit neu.",
        modelFailed: "Das Trennungsmodell konnte nicht geladen werden. Öffne Separatit erneut.",
        createCaptureFailed: "Die Audioaufnahme konnte nicht erstellt werden.",
        connectOutputFailed: "Die Verbindung zur Systemausgabe ist fehlgeschlagen.",
        connectCaptureFailed: "Die Audioaufnahme konnte nicht verbunden werden.",
        prepareFailed: "Die Audioverarbeitung konnte nicht vorbereitet werden.",
        startFailed: "Die Audioverarbeitung konnte nicht gestartet werden.",
        allowRecording: "Erlaube die Aufnahme von Systemaudio und versuche es erneut.",
        checkOutput: "Prüfe das Ausgabegerät und versuche es erneut.",
        sentenceSpace: " "
    )
}
