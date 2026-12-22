import UIKit
import AVFoundation

/// 声音自我介绍。
///
/// 对应 Android `user-lib/activity/VoiceIntroActivity`:
/// - 展示已有语音(播放 / 删除)
/// - 重新录制(最长 15 秒)
/// - 上传后调用 `user/userExtend/setVoiceUrl` 保存
///
/// Android 的录音弹层 `RecordVoicePop` 限制至少 2 秒、最长 15 秒,
/// 保存时只传 `voiceUrl`;后端 Controller 还声明了 `voiceDuration`,
/// 这里顺手一起传(服务端会存时长,个人主页展示更稳定)。
///
/// 上传复用 `common/fileUploadAli`(同 `Uploader`),录音文件后缀 `.m4a`。
final class VoiceIntroViewController: BaseViewController {

    private enum LocalState {
        case idle
        case recording
        case recorded(URL, TimeInterval)
    }

    private let initialVoiceURL: String?
    private let initialVoiceDuration: Int?
    private let onChanged: ((String?, Int?) -> Void)?

    private var savedVoiceURL: String?
    private var savedVoiceDuration: Int = 0
    private var localState: LocalState = .idle
    private var recordedFileURL: URL?
    private var recorder: AVAudioRecorder?
    private var player: AVPlayer?
    private var recordingTimer: Timer?
    private var playbackTimer: Timer?
    private var recordingElapsed: TimeInterval = 0
    private var playbackDuration: TimeInterval = 0
    private var isPlaying = false
    private var isUploading = false
    private var isFetching = false

    private let statusLabel = UILabel()
    private let timeLabel = UILabel()
    private let recordButton = UIButton(type: .system)
    private let playButton = UIButton(type: .system)
    private let saveButton = UIButton(type: .system)
    private let deleteButton = UIButton(type: .system)

    init(voiceUrl: String? = nil,
         voiceDuration: Int? = nil,
         onChanged: ((String?, Int?) -> Void)? = nil) {
        self.initialVoiceURL = voiceUrl
        self.initialVoiceDuration = voiceDuration
        self.onChanged = onChanged
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "声音自我介绍"
        setupUI()

        if let initialVoiceURL {
            savedVoiceURL = initialVoiceURL.isEmpty ? nil : initialVoiceURL
            savedVoiceDuration = initialVoiceDuration ?? 0
            render()
        } else if let initialVoiceDuration {
            savedVoiceDuration = initialVoiceDuration
            render()
            loadMyVoice()
        } else {
            render()
            loadMyVoice()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        stopPlayback()
        if case .recording = localState {
            discardLocalRecording()
        }
        if case .recorded = localState {
            discardLocalRecording()
        }
        try? AVAudioSession.sharedInstance().setActive(false,
                                                        options: .notifyOthersOnDeactivation)
    }

    deinit {
        recordingTimer?.invalidate()
        playbackTimer?.invalidate()
    }

    // MARK: - UI

    private func setupUI() {
        let card = UIView()
        card.backgroundColor = Theme.Color.surface
        card.layer.cornerRadius = Theme.Metric.cornerLarge
        card.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.font = Theme.Font.bodyMedium
        statusLabel.textColor = Theme.Color.textPrimary
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        timeLabel.font = UIFont.monospacedDigitSystemFont(ofSize: 30, weight: .semibold)
        timeLabel.textColor = Theme.Color.textPrimary
        timeLabel.textAlignment = .center
        timeLabel.translatesAutoresizingMaskIntoConstraints = false

        card.addSubview(statusLabel)
        card.addSubview(timeLabel)

        let hintLabel = UILabel()
        hintLabel.text = "最长15秒。保存后会显示在你的个人主页，其他用户可点击播放。"
        hintLabel.font = Theme.Font.caption
        hintLabel.textColor = Theme.Color.textTertiary
        hintLabel.numberOfLines = 0
        hintLabel.textAlignment = .center
        hintLabel.translatesAutoresizingMaskIntoConstraints = false

        configure(recordButton, title: "开始录音", background: Theme.Color.brand, titleColor: .white)
        recordButton.addTarget(self, action: #selector(recordTapped), for: .touchUpInside)

        configure(playButton, title: "播放", background: Theme.Color.surfaceElevated,
                  titleColor: Theme.Color.textPrimary)
        playButton.addTarget(self, action: #selector(playTapped), for: .touchUpInside)

        configure(saveButton, title: "保存", background: Theme.Color.brand, titleColor: .white)
        saveButton.addTarget(self, action: #selector(saveTapped), for: .touchUpInside)

        configure(deleteButton, title: "删除语音", background: Theme.Color.surfaceElevated,
                  titleColor: Theme.Color.live)
        deleteButton.addTarget(self, action: #selector(deleteTapped), for: .touchUpInside)

        let buttonStack = UIStackView(arrangedSubviews: [recordButton, playButton, saveButton, deleteButton])
        buttonStack.axis = .vertical
        buttonStack.spacing = 12
        buttonStack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)
        view.addSubview(hintLabel)
        view.addSubview(buttonStack)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 24),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            card.heightAnchor.constraint(equalToConstant: 150),

            statusLabel.topAnchor.constraint(equalTo: card.topAnchor, constant: 30),
            statusLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            timeLabel.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 14),
            timeLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            timeLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),

            hintLabel.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 18),
            hintLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            hintLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),

            buttonStack.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 22),
            buttonStack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 40),
            buttonStack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -40)
        ])
    }

    private func configure(_ button: UIButton,
                           title: String,
                           background: UIColor,
                           titleColor: UIColor) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.bodyMedium
        button.setTitleColor(titleColor, for: .normal)
        button.backgroundColor = background
        button.layer.cornerRadius = 22
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
    }

    // MARK: - 渲染

    private func render() {
        let hasSavedVoice = !(savedVoiceURL ?? "").isEmpty
        let hasPlayable: Bool
        let isRecording: Bool

        switch localState {
        case .idle:
            isRecording = false
            hasPlayable = hasSavedVoice
        case .recording:
            isRecording = true
            hasPlayable = false
        case .recorded:
            isRecording = false
            hasPlayable = true
        }

        recordButton.isHidden = false
        playButton.isHidden = !hasPlayable
        recordButton.isEnabled = !isUploading && !isFetching
        playButton.isEnabled = !isUploading
        saveButton.isEnabled = !isUploading
        deleteButton.isEnabled = !isUploading

        if isUploading {
            saveButton.setTitle("上传中…", for: .normal)
        } else {
            saveButton.setTitle("保存", for: .normal)
        }

        switch localState {
        case .idle:
            if hasSavedVoice {
                recordButton.setTitle("重新录制", for: .normal)
                playButton.setTitle(isPlaying ? "暂停" : "播放", for: .normal)
                statusLabel.text = isPlaying ? "正在播放…" : "已保存语音介绍"
                deleteButton.setTitle("删除语音", for: .normal)
                deleteButton.isHidden = false
                saveButton.isHidden = true
                if !isPlaying {
                    timeLabel.text = savedVoiceDuration > 0 ? "\(savedVoiceDuration)S" : "语音介绍"
                }
            } else {
                recordButton.setTitle("开始录音", for: .normal)
                statusLabel.text = isFetching ? "加载中…" : "还没有录制语音"
                deleteButton.isHidden = true
                saveButton.isHidden = true
                timeLabel.text = "--"
            }

        case .recording:
            recordButton.setTitle("停止录音", for: .normal)
            statusLabel.text = "录音中…"
            deleteButton.isHidden = true
            saveButton.isHidden = true
            timeLabel.text = String(format: "%.0fS / 15S", recordingElapsed)

        case let .recorded(_, duration):
            recordButton.setTitle("重新录制", for: .normal)
            playButton.setTitle(isPlaying ? "暂停" : "试听", for: .normal)
            statusLabel.text = isPlaying ? "正在试听…" : "录音完成，可以试听或保存"
            deleteButton.setTitle("放弃录音", for: .normal)
            deleteButton.isHidden = false
            saveButton.isHidden = false
            if !isPlaying {
                timeLabel.text = "\(Int(duration.rounded()))S"
            }
        }
    }

    // MARK: - 加载

    private func loadMyVoice() {
        isFetching = true
        render()
        Task {
            do {
                let info = try await ProfileEditService.fetchMyInfo()
                await MainActor.run {
                    self.savedVoiceURL = (info.voiceUrl ?? "").isEmpty ? nil : info.voiceUrl
                    self.savedVoiceDuration = info.voiceDuration ?? 0
                    self.isFetching = false
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.isFetching = false
                    self.render()
                    self.showError(error)
                }
            }
        }
    }

    // MARK: - 录音

    @objc private func recordTapped() {
        switch localState {
        case .recording:
            stopRecording()
        case .idle, .recorded:
            startRecording()
        }
    }

    private func startRecording() {
        guard !isUploading, !isFetching else { return }
        stopPlayback()

        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                if granted {
                    self.beginRecording()
                } else {
                    self.showToast("录音需要麦克风权限，请在系统设置中开启")
                }
            }
        }
    }

    private func beginRecording() {
        if case .recorded(let oldURL, _) = localState {
            try? FileManager.default.removeItem(at: oldURL)
            recordedFileURL = nil
        }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)

            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("voice_intro_\(UUID().uuidString).m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100.0,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.delegate = self
            recorder.prepareToRecord()
            guard recorder.record() else {
                showToast("录音启动失败，请稍后重试")
                return
            }

            self.recorder = recorder
            recordedFileURL = url
            recordingElapsed = 0
            localState = .recording
            render()

            recordingTimer?.invalidate()
            recordingTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                guard let self, let recorder = self.recorder else { return }
                self.recordingElapsed = recorder.currentTime
                self.timeLabel.text = String(format: "%.0fS / 15S", self.recordingElapsed)
                if self.recordingElapsed >= 15 {
                    self.stopRecording()
                }
            }

        } catch {
            showToast("录音启动失败，请检查麦克风权限")
        }
    }

    private func stopRecording() {
        guard recorder != nil else { return }
        recordingTimer?.invalidate()
        recordingTimer = nil

        let duration = max(recordingElapsed, recorder?.currentTime ?? 0)
        recorder?.stop()
        recorder = nil

        guard let url = recordedFileURL, duration >= 0.3 else {
            if let url = recordedFileURL {
                try? FileManager.default.removeItem(at: url)
            }
            recordedFileURL = nil
            localState = .idle
            render()
            showToast("录音时间太短，请重新录制")
            return
        }

        localState = .recorded(url, duration)
        render()
    }

    private func discardLocalRecording() {
        if case .recorded(let url, _) = localState {
            try? FileManager.default.removeItem(at: url)
        }
        if let recorder {
            recorder.stop()
            self.recorder = nil
        }
        recordingTimer?.invalidate()
        recordingTimer = nil
        recordedFileURL = nil
        recordingElapsed = 0
        localState = .idle
        render()
    }

    // MARK: - 播放

    @objc private func playTapped() {
        if isPlaying {
            stopPlayback()
            render()
            return
        }

        guard let playable = currentPlayable() else { return }
        stopPlayback()

        let item = AVPlayerItem(url: playable.url)
        let player = AVPlayer(playerItem: item)
        self.player = player
        playbackDuration = playable.duration

        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)

        player.play()
        isPlaying = true
        render()

        playbackTimer?.invalidate()
        playbackTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self, let player = self.player else { return }
            let elapsed = player.currentTime().seconds
            guard elapsed.isFinite else { return }
            if self.playbackDuration > 0 {
                if elapsed >= self.playbackDuration - 0.15 {
                    self.stopPlayback()
                    self.render()
                    return
                }
                self.timeLabel.text = String(format: "%.0fS / %.0fS", elapsed, self.playbackDuration)
            } else {
                self.timeLabel.text = String(format: "%.0fS", elapsed)
            }
        }
    }

    private func currentPlayable() -> (url: URL, duration: TimeInterval)? {
        if case let .recorded(url, duration) = localState {
            return (url, duration)
        }
        if let saved = savedVoiceURL, let url = URL(string: saved) {
            return (url, TimeInterval(savedVoiceDuration))
        }
        return nil
    }

    private func stopPlayback() {
        playbackTimer?.invalidate()
        playbackTimer = nil
        player?.pause()
        player = nil
        isPlaying = false
    }

    // MARK: - 保存 / 删除

    @objc private func saveTapped() {
        guard case let .recorded(url, duration) = localState else { return }
        guard duration >= 2 else {
            showToast("音频时间小于2S，请重新录制")
            return
        }
        guard let data = try? Data(contentsOf: url) else {
            showToast("读取录音失败，请重新录制")
            return
        }

        stopPlayback()
        isUploading = true
        render()
        showLoading("上传中")

        Task {
            do {
                let remoteURL = try await ProfileEditService.uploadFile(
                    data: data,
                    fileName: "voice_\(UUID().uuidString).m4a",
                    mimeType: "audio/mp4"
                )
                let seconds = Int(duration.rounded())
                try await ProfileEditService.setVoice(url: remoteURL, duration: seconds)
                await MainActor.run {
                    self.hideLoading()
                    self.isUploading = false
                    self.savedVoiceURL = remoteURL
                    self.savedVoiceDuration = seconds
                    self.localState = .idle
                    try? FileManager.default.removeItem(at: url)
                    self.recordedFileURL = nil
                    self.recordingElapsed = 0
                    self.onChanged?(remoteURL, seconds)
                    self.showToast("保存成功")
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.isUploading = false
                    self.render()
                    self.showError(error)
                }
            }
        }
    }

    @objc private func deleteTapped() {
        switch localState {
        case .recorded:
            discardLocalRecording()
            showToast("已放弃本次录音")
        case .idle:
            guard !(savedVoiceURL ?? "").isEmpty else { return }
            let alert = UIAlertController(title: "温馨提醒",
                                          message: "是否删除该录音？",
                                          preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "删除", style: .destructive) { [weak self] _ in
                self?.deleteSavedVoice()
            })
            present(alert, animated: true)
        case .recording:
            break
        }
    }

    private func deleteSavedVoice() {
        guard !isUploading else { return }
        isUploading = true
        render()
        showLoading("删除中")
        Task {
            do {
                try await ProfileEditService.removeVoice()
                await MainActor.run {
                    self.hideLoading()
                    self.isUploading = false
                    self.savedVoiceURL = nil
                    self.savedVoiceDuration = 0
                    self.onChanged?(nil, nil)
                    self.showToast("删除成功")
                    self.render()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.isUploading = false
                    self.render()
                    self.showError(error)
                }
            }
        }
    }
}

extension VoiceIntroViewController: AVAudioRecorderDelegate {

    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.recorder != nil else { return }
            self.stopRecording()
            if !flag {
                self.showToast("录音中断，请重新录制")
            }
        }
    }
}
