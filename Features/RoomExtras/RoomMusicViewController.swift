import AVFoundation
import UIKit

/// 房间音乐 / KTV 伴奏播放页。
///
/// 接口全部来自 `RestMusicController`：
/// - 我的音乐库 `music/music/musicList`
/// - 播放列表 `music/music/playMusicList`
/// - 当前播放 `music/music/playMusicDetail`
/// - 加入 / 移除 `addPlayMusic` / `deletePlayMusic`
/// - 切歌 / 暂停 / 停止 `startPlay` / `stopPlay`
///
/// 声音播放统一走 `RoomMusicPlayback`：房主用 TRTC `TXAudioEffectManager`
/// 播放并混音到远端（`publish=true`），其余端通过房间群
/// `start_play` / `stop_play` 信令同步 UI，不重复本地播放。
final class RoomMusicViewController: BaseViewController {

    private let roomId: String

    private var playlist: [RoomMusicTrack] = []
    private var library: [RoomMusicTrack] = []
    private var current: RoomMusicTrack?

    private var requestId = 0
    private var isLoading = false

    private let headerView = UIView()
    private let coverView = UIImageView()
    private let trackNameLabel = UILabel()
    private let trackStateLabel = UILabel()
    private let playPauseButton = UIButton(type: .system)
    private let stopButton = UIButton(type: .system)
    private let segmentedControl = UISegmentedControl(items: ["播放列表", "我的音乐"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let refreshControl = UIRefreshControl()
    private let notice = RoomExtrasNoticeView()

    init(roomId: String) {
        self.roomId = roomId
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        RoomMusicPlayback.shared.onChange = nil
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "房间音乐"
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            title: "上传本地音乐", style: .plain, target: self, action: #selector(uploadMusicTapped)
        )
        setupUI()
        bindPlayback()
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再使用房间音乐", retryTitle: nil)
            updateHeader()
            return
        }
        load(showSpinner: true)
    }

    // MARK: - UI

    private func setupUI() {
        headerView.backgroundColor = Theme.Color.surface
        headerView.layer.cornerRadius = Theme.Metric.cornerLarge
        headerView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(headerView)

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = 12
        coverView.backgroundColor = Theme.Color.surfaceElevated
        coverView.image = UIImage(systemName: "music.note")
        coverView.tintColor = Theme.Color.textTertiary
        coverView.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(coverView)

        trackNameLabel.font = Theme.Font.bodyMedium
        trackNameLabel.textColor = Theme.Color.textPrimary
        trackNameLabel.numberOfLines = 1
        trackNameLabel.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(trackNameLabel)

        trackStateLabel.font = Theme.Font.caption
        trackStateLabel.textColor = Theme.Color.textSecondary
        trackStateLabel.translatesAutoresizingMaskIntoConstraints = false
        headerView.addSubview(trackStateLabel)

        style(button: playPauseButton, title: "暂无歌曲")
        playPauseButton.addTarget(self, action: #selector(playPauseTapped), for: .touchUpInside)
        headerView.addSubview(playPauseButton)

        style(button: stopButton, title: "停止")
        stopButton.addTarget(self, action: #selector(stopTapped), for: .touchUpInside)
        headerView.addSubview(stopButton)

        segmentedControl.selectedSegmentIndex = 0
        segmentedControl.selectedSegmentTintColor = Theme.Color.brand
        segmentedControl.backgroundColor = Theme.Color.surface
        segmentedControl.setTitleTextAttributes([.foregroundColor: Theme.Color.textPrimary,
                                                 .font: Theme.Font.caption], for: .normal)
        segmentedControl.setTitleTextAttributes([.foregroundColor: UIColor.white,
                                                 .font: Theme.Font.caption], for: .selected)
        segmentedControl.addTarget(self, action: #selector(segmentChanged), for: .valueChanged)
        segmentedControl.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(segmentedControl)

        tableView.backgroundColor = .clear
        tableView.separatorStyle = .none
        tableView.rowHeight = 72
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(RoomMusicTrackCell.self,
                           forCellReuseIdentifier: RoomMusicTrackCell.reuseID)
        tableView.refreshControl = refreshControl
        refreshControl.tintColor = Theme.Color.textSecondary
        refreshControl.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        notice.translatesAutoresizingMaskIntoConstraints = false
        notice.isHidden = true
        notice.onRetry = { [weak self] in self?.load(showSpinner: true) }
        view.addSubview(notice)

        NSLayoutConstraint.activate([
            headerView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
            headerView.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            headerView.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            headerView.heightAnchor.constraint(equalToConstant: 92),

            coverView.leadingAnchor.constraint(equalTo: headerView.leadingAnchor, constant: 12),
            coverView.centerYAnchor.constraint(equalTo: headerView.centerYAnchor),
            coverView.widthAnchor.constraint(equalToConstant: 68),
            coverView.heightAnchor.constraint(equalToConstant: 68),

            trackNameLabel.leadingAnchor.constraint(equalTo: coverView.trailingAnchor, constant: 12),
            trackNameLabel.topAnchor.constraint(equalTo: headerView.topAnchor, constant: 16),
            trackNameLabel.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -12),

            trackStateLabel.leadingAnchor.constraint(equalTo: trackNameLabel.leadingAnchor),
            trackStateLabel.topAnchor.constraint(equalTo: trackNameLabel.bottomAnchor, constant: 4),
            trackStateLabel.trailingAnchor.constraint(lessThanOrEqualTo: playPauseButton.leadingAnchor, constant: -8),

            stopButton.trailingAnchor.constraint(equalTo: headerView.trailingAnchor, constant: -12),
            stopButton.bottomAnchor.constraint(equalTo: headerView.bottomAnchor, constant: -12),
            stopButton.widthAnchor.constraint(equalToConstant: 44),
            stopButton.heightAnchor.constraint(equalToConstant: 28),

            playPauseButton.trailingAnchor.constraint(equalTo: stopButton.leadingAnchor, constant: -8),
            playPauseButton.bottomAnchor.constraint(equalTo: stopButton.bottomAnchor),
            playPauseButton.widthAnchor.constraint(equalToConstant: 56),
            playPauseButton.heightAnchor.constraint(equalToConstant: 28),

            segmentedControl.topAnchor.constraint(equalTo: headerView.bottomAnchor, constant: 12),
            segmentedControl.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            segmentedControl.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),

            tableView.topAnchor.constraint(equalTo: segmentedControl.bottomAnchor, constant: 8),
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            notice.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            notice.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            notice.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24)
        ])

        updateHeader()
    }

    private func style(button: UIButton, title: String) {
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = Theme.Font.caption
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = Theme.Color.brand
        button.layer.cornerRadius = 14
        button.translatesAutoresizingMaskIntoConstraints = false
    }

    // MARK: - 加载

    @objc private func pullToRefresh() {
        load(showSpinner: false)
    }

    @objc private func segmentChanged() {
        tableView.reloadData()
        updateNotice()
    }

    // MARK: - 播放状态同步

    private func bindPlayback() {
        RoomMusicPlayback.shared.onChange = { [weak self] track, status in
            self?.applyPlayback(track, status)
        }
        if let track = RoomMusicPlayback.shared.current {
            applyPlayback(track, RoomMusicPlayback.shared.status)
        }
    }

    private func applyPlayback(_ track: RoomMusicTrack?, _ status: Int) {
        if let track {
            current = track.settingPlayStatus(status)
            playlist = playlist.map { item in
                item.settingPlayStatus(item.id == track.id ? status : 0)
            }
        } else {
            current = nil
            playlist = playlist.map { $0.settingPlayStatus(0) }
        }
        tableView.reloadData()
        updateHeader()
        updateNotice()
    }

    private var showingPlaylist: Bool { segmentedControl.selectedSegmentIndex == 0 }

    private var visibleTracks: [RoomMusicTrack] {
        showingPlaylist ? playlist : library
    }

    private func load(showSpinner: Bool) {
        guard AuthManager.shared.isLoggedIn else {
            updateNotice()
            return
        }
        requestId += 1
        let currentRequest = requestId
        isLoading = true
        if showSpinner { showLoading("加载房间音乐") }

        Task {
            do {
                let playlistResult = try await RoomExtrasService.fetchMusicPlaylist(roomId: roomId)
                let libraryResult = try await RoomExtrasService.fetchMusicLibrary(roomId: roomId)
                let currentTrack = try await RoomExtrasService.fetchCurrentMusic(roomId: roomId)

                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.isLoading = false
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.playlist = playlistResult.items
                    self.library = libraryResult.items
                    self.current = RoomMusicPlayback.shared.current ?? currentTrack
                    self.tableView.reloadData()
                    self.updateHeader()
                    self.updateNotice()
                }
            } catch {
                await MainActor.run {
                    guard currentRequest == self.requestId else { return }
                    self.isLoading = false
                    self.hideLoading()
                    self.refreshControl.endRefreshing()
                    self.showError(error)
                    if self.playlist.isEmpty && self.library.isEmpty {
                        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                        self.notice.show("加载音乐失败：\(message)")
                    } else {
                        self.updateNotice()
                    }
                }
            }
        }
    }

    private func refreshSilently() {
        load(showSpinner: false)
    }

    private func updateNotice() {
        guard AuthManager.shared.isLoggedIn else {
            notice.show("请先登录后再使用房间音乐", retryTitle: nil)
            return
        }
        if visibleTracks.isEmpty {
            let message = showingPlaylist
                ? "播放列表为空，可以在「我的音乐」里添加歌曲"
                : "音乐库为空，请先在 App 端上传音乐"
            notice.show(message, retryTitle: "刷新")
        } else {
            notice.hide()
        }
    }

    private func updateHeader() {
        if let current {
            trackNameLabel.text = current.name
            coverView.setImage(url: current.coverURL.flatMap(URL.init(string:)),
                               placeholder: UIImage(systemName: "music.note"))
            trackStateLabel.text = current.isPlaying ? "播放中" : (current.isPaused ? "已暂停" : "未播放")
            playPauseButton.setTitle(current.isPlaying ? "暂停" : (current.isPaused ? "继续" : "播放"),
                                     for: .normal)
            playPauseButton.isEnabled = true
            stopButton.isEnabled = true
        } else {
            trackNameLabel.text = "暂无播放歌曲"
            coverView.setImage(url: nil, placeholder: UIImage(systemName: "music.note"))
            trackStateLabel.text = "从播放列表选择一首歌开始"
            playPauseButton.setTitle("播放", for: .normal)
            playPauseButton.isEnabled = false
            stopButton.isEnabled = false
        }
        playPauseButton.alpha = playPauseButton.isEnabled ? 1 : 0.4
        stopButton.alpha = stopButton.isEnabled ? 1 : 0.4
    }

    // MARK: - 播放控制

    @objc private func playPauseTapped() {
        guard let current else {
            showToast("请先在播放列表中选择歌曲")
            return
        }
        if current.isPlaying {
            pauseCurrent()
        } else {
            start(track: current)
        }
    }

    @objc private func stopTapped() {
        guard current != nil else { return }
        showLoading("停止播放")
        Task {
            do {
                try await RoomExtrasService.stopMusic(roomId: roomId, pause: false)
                await MainActor.run {
                    self.hideLoading()
                    self.current = nil
                    self.playlist = self.playlist.map { $0.settingPlayStatus(0) }
                    self.stopLocalPlayback()
                    self.tableView.reloadData()
                    self.updateHeader()
                    self.updateNotice()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func pauseCurrent() {
        showLoading("暂停播放")
        Task {
            do {
                try await RoomExtrasService.stopMusic(roomId: roomId, pause: true)
                await MainActor.run {
                    self.hideLoading()
                    let pausedId = self.current?.id
                    self.current = self.current?.settingPlayStatus(2)
                    self.playlist = self.playlist.map { track in
                        track.settingPlayStatus(track.id == pausedId ? 2 : 0)
                    }
                    RoomMusicPlayback.shared.pause()
                    self.tableView.reloadData()
                    self.updateHeader()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func start(track: RoomMusicTrack) {
        guard !track.id.isEmpty else {
            showToast("歌曲数据缺少编号")
            return
        }
        showLoading("切歌")
        Task {
            do {
                try await RoomExtrasService.startMusic(playlistId: track.id)
                await MainActor.run {
                    self.hideLoading()
                    self.current = track.settingPlayStatus(1)
                    self.playlist = self.playlist.map { item in
                        item.settingPlayStatus(item.id == track.id ? 1 : 0)
                    }
                    self.playLocal(track)
                    self.tableView.reloadData()
                    self.updateHeader()
                    self.updateNotice()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func playLocal(_ track: RoomMusicTrack) {
        // 原实现用本机 AVPlayer 播放,只有自己听得到。
        // 现在统一走 `RoomMusicPlayback`(TRTC BGM publish=true),其他端通过 `start_play`
        // 信令同步同一首歌,主播播放的 BGM 会混进 TRTC 音频流。
        RoomMusicPlayback.shared.handleStart(track)
    }

    private func stopLocalPlayback() {
        RoomMusicPlayback.shared.stop()
    }

    // MARK: - 本地音乐上传

    @objc private func uploadMusicTapped() {
        guard AuthManager.shared.isLoggedIn else {
            showToast("请先登录")
            return
        }
        let picker = UIDocumentPickerViewController(documentTypes: ["public.audio"], in: .import)
        picker.delegate = self
        picker.allowsMultipleSelection = false
        present(picker, animated: true)
    }

    private func uploadLocalMusic(at url: URL) {
        let fileName = url.deletingPathExtension().lastPathComponent
        guard !fileName.isEmpty else {
            showToast("文件名无效")
            return
        }

        showLoading("上传中")
        Task {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            do {
                let data = try Data(contentsOf: url)
                let ext = url.pathExtension.lowercased()
                let mimeType: String
                switch ext {
                case "mp3": mimeType = "audio/mpeg"
                case "m4a": mimeType = "audio/mp4"
                case "aac": mimeType = "audio/aac"
                case "wav": mimeType = "audio/wav"
                default: mimeType = "application/octet-stream"
                }

                let remoteURL = try await Uploader.uploadFile(
                    data,
                    fileName: "music_\(UUID().uuidString).\(ext.isEmpty ? "mp3" : ext)",
                    mimeType: mimeType
                )

                let durationText: String
                let asset = AVURLAsset(url: url)
                let duration = asset.duration.seconds
                if duration.isFinite, duration > 0 {
                    let total = Int(duration.rounded())
                    durationText = String(format: "%02d:%02d", total / 60, total % 60)
                } else {
                    durationText = "00:00"
                }

                try await RoomExtrasService.addMusic(name: fileName,
                                                    url: remoteURL,
                                                    singer: "",
                                                    musicNum: durationText)
                await MainActor.run {
                    self.hideLoading()
                    self.showToast("上传成功，已加入音乐库")
                    self.segmentedControl.selectedSegmentIndex = 1
                    self.tableView.reloadData()
                    self.load(showSpinner: false)
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    // MARK: - 本地文件选择

extension RoomMusicViewController: UIDocumentPickerDelegate {

    func documentPicker(_ controller: UIDocumentPickerViewController,
                        didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { return }
        uploadLocalMusic(at: url)
    }
}

// MARK: - 播放列表操作

    private func addToPlaylist(_ track: RoomMusicTrack) {
        guard !track.isInPlaylist else {
            showToast("已在播放列表中")
            return
        }
        showLoading("添加歌曲")
        Task {
            do {
                try await RoomExtrasService.addMusicToPlaylist(roomId: roomId, musicIds: [track.id])
                await MainActor.run {
                    self.hideLoading()
                    self.library = self.library.map { item in
                        item.id == track.id ? item.settingInPlaylist(true) : item
                    }
                    self.showToast("已加入播放列表")
                    self.refreshSilently()
                }
            } catch {
                await MainActor.run {
                    self.hideLoading()
                    self.showError(error)
                }
            }
        }
    }

    private func deleteFromLibrary(_ track: RoomMusicTrack,
                                   completion: @escaping (Bool) -> Void) {
        Task {
            do {
                try await RoomExtrasService.deleteMusic(musicIds: [track.id])
                await MainActor.run {
                    completion(true)
                    self.library.removeAll { $0.id == track.id }
                    self.playlist.removeAll { $0.id == track.id }
                    if self.current?.id == track.id {
                        self.current = nil
                        self.stopLocalPlayback()
                    }
                    self.tableView.reloadData()
                    self.updateHeader()
                    self.updateNotice()
                }
            } catch {
                await MainActor.run {
                    completion(false)
                    self.showError(error)
                }
            }
        }
    }

    private func removeFromPlaylist(_ track: RoomMusicTrack,
                                    completion: @escaping (Bool) -> Void) {
        Task {
            do {
                try await RoomExtrasService.removeMusicFromPlaylist(playlistIds: [track.id])
                await MainActor.run {
                    completion(true)
                    if self.current?.id == track.id {
                        self.current = nil
                        self.stopLocalPlayback()
                    }
                    self.playlist.removeAll { $0.id == track.id }
                    self.tableView.reloadData()
                    self.updateHeader()
                    self.updateNotice()
                    self.refreshSilently()
                }
            } catch {
                await MainActor.run {
                    completion(false)
                    self.showError(error)
                }
            }
        }
    }
}

// MARK: - Table

extension RoomMusicViewController: UITableViewDataSource, UITableViewDelegate {

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        visibleTracks.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: RoomMusicTrackCell.reuseID,
                                                 for: indexPath)
        guard visibleTracks.indices.contains(indexPath.row) else { return cell }
        let track = visibleTracks[indexPath.row]

        if let cell = cell as? RoomMusicTrackCell {
            let isCurrent = current?.id == track.id
            if showingPlaylist {
                cell.configure(track: track,
                               isCurrent: isCurrent,
                               actionTitle: track.isPlaying ? "暂停" : "播放",
                               actionEnabled: true)
                cell.onAction = { [weak self] in
                    guard let self else { return }
                    if let current = self.current, current.id == track.id, current.isPlaying {
                        self.pauseCurrent()
                    } else {
                        self.start(track: track)
                    }
                }
            } else {
                cell.configure(track: track,
                               isCurrent: false,
                               actionTitle: track.isInPlaylist ? "已添加" : "添加",
                               actionEnabled: !track.isInPlaylist)
                cell.onAction = { [weak self] in
                    self?.addToPlaylist(track)
                }
            }
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        guard visibleTracks.indices.contains(indexPath.row) else { return }
        if showingPlaylist {
            let track = visibleTracks[indexPath.row]
            if let current = current, current.id == track.id, current.isPlaying {
                pauseCurrent()
            } else {
                start(track: track)
            }
        } else {
            addToPlaylist(visibleTracks[indexPath.row])
        }
    }

    func tableView(_ tableView: UITableView,
                   trailingSwipeActionsConfigurationForRowAt indexPath: IndexPath)
        -> UISwipeActionsConfiguration? {
        guard visibleTracks.indices.contains(indexPath.row) else { return nil }
        let track = visibleTracks[indexPath.row]
        if showingPlaylist {
            let action = UIContextualAction(style: .destructive, title: "移除") { [weak self] _, _, completion in
                self?.removeFromPlaylist(track, completion: completion)
            }
            return UISwipeActionsConfiguration(actions: [action])
        }
        let action = UIContextualAction(style: .destructive, title: "删除") { [weak self] _, _, completion in
            self?.deleteFromLibrary(track, completion: completion)
        }
        return UISwipeActionsConfiguration(actions: [action])
    }
}

// MARK: - 单元格

private final class RoomMusicTrackCell: UITableViewCell {

    static let reuseID = "RoomMusicTrackCell"

    var onAction: (() -> Void)?

    private let coverView = UIImageView()
    private let nameLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let actionButton = UIButton(type: .system)

    override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        backgroundColor = .clear
        selectionStyle = .none

        coverView.contentMode = .scaleAspectFill
        coverView.clipsToBounds = true
        coverView.layer.cornerRadius = 8
        coverView.backgroundColor = Theme.Color.surfaceElevated
        coverView.image = UIImage(systemName: "music.note")
        coverView.tintColor = Theme.Color.textTertiary
        coverView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(coverView)

        nameLabel.font = Theme.Font.bodyMedium
        nameLabel.textColor = Theme.Color.textPrimary
        nameLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(nameLabel)

        subtitleLabel.font = Theme.Font.caption
        subtitleLabel.textColor = Theme.Color.textTertiary
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(subtitleLabel)

        actionButton.titleLabel?.font = Theme.Font.caption
        actionButton.setTitleColor(Theme.Color.brand, for: .normal)
        actionButton.layer.borderWidth = 1
        actionButton.layer.borderColor = Theme.Color.brand.cgColor
        actionButton.layer.cornerRadius = 14
        actionButton.addTarget(self, action: #selector(actionTapped), for: .touchUpInside)
        actionButton.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(actionButton)

        NSLayoutConstraint.activate([
            coverView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
            coverView.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            coverView.widthAnchor.constraint(equalToConstant: 48),
            coverView.heightAnchor.constraint(equalToConstant: 48),

            nameLabel.leadingAnchor.constraint(equalTo: coverView.trailingAnchor, constant: 12),
            nameLabel.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 16),
            nameLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            subtitleLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            subtitleLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            subtitleLabel.trailingAnchor.constraint(lessThanOrEqualTo: actionButton.leadingAnchor, constant: -8),

            actionButton.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
            actionButton.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
            actionButton.widthAnchor.constraint(equalToConstant: 60),
            actionButton.heightAnchor.constraint(equalToConstant: 28)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        onAction = nil
    }

    func configure(track: RoomMusicTrack,
                   isCurrent: Bool,
                   actionTitle: String,
                   actionEnabled: Bool) {
        coverView.setImage(url: track.coverURL.flatMap(URL.init(string:)),
                           placeholder: UIImage(systemName: "music.note"))
        nameLabel.text = track.name
        let currentPrefix = isCurrent ? "当前 · " : ""
        subtitleLabel.text = currentPrefix + track.subtitle
        actionButton.setTitle(actionTitle, for: .normal)
        actionButton.isEnabled = actionEnabled
        actionButton.alpha = actionEnabled ? 1 : 0.4
    }

    @objc private func actionTapped() {
        onAction?()
    }
}

