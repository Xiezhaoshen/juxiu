import UIKit

/// 全屏看图。
///
/// Android 使用 `BigImageUtils` / `XPopup` 的图片查看器(iOS 端没有对应库),
/// 这里用 `UIScrollView` 实现缩放,用左右按钮翻页,不引入新的依赖。
final class PhotoBrowserViewController: BaseViewController {

    private let images: [String]
    private var index: Int

    private let scrollView = UIScrollView()
    private let imageView = UIImageView()
    private let counterLabel = UILabel()
    private let prevButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)

    init(images: [String], startIndex: Int) {
        self.images = images
        self.index = max(0, min(startIndex, max(images.count - 1, 0)))
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "查看图片"
        navigationController?.navigationBar.tintColor = .white
        setupUI()
        showImage()
    }

    private func setupUI() {
        view.backgroundColor = .black

        scrollView.backgroundColor = .black
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = 3
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.bouncesZoom = true
        scrollView.delegate = self
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        imageView.contentMode = .scaleAspectFit
        imageView.backgroundColor = .black
        imageView.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(scrollView)
        scrollView.addSubview(imageView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),

            imageView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            imageView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            imageView.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor),
            imageView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])

        prevButton.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        prevButton.tintColor = .white
        prevButton.backgroundColor = Theme.Color.scrim(0.4)
        prevButton.layer.cornerRadius = 22
        prevButton.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        prevButton.translatesAutoresizingMaskIntoConstraints = false

        nextButton.setImage(UIImage(systemName: "chevron.right"), for: .normal)
        nextButton.tintColor = .white
        nextButton.backgroundColor = Theme.Color.scrim(0.4)
        nextButton.layer.cornerRadius = 22
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        nextButton.translatesAutoresizingMaskIntoConstraints = false

        counterLabel.font = Theme.Font.caption
        counterLabel.textColor = .white
        counterLabel.textAlignment = .center
        counterLabel.backgroundColor = Theme.Color.scrim(0.4)
        counterLabel.layer.cornerRadius = 10
        counterLabel.layer.masksToBounds = true
        counterLabel.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(prevButton)
        view.addSubview(nextButton)
        view.addSubview(counterLabel)

        NSLayoutConstraint.activate([
            prevButton.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            prevButton.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            prevButton.widthAnchor.constraint(equalToConstant: 44),
            prevButton.heightAnchor.constraint(equalToConstant: 44),

            nextButton.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            nextButton.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            nextButton.widthAnchor.constraint(equalToConstant: 44),
            nextButton.heightAnchor.constraint(equalToConstant: 44),

            counterLabel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            counterLabel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            counterLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 56),
            counterLabel.heightAnchor.constraint(equalToConstant: 24)
        ])

        let single = images.count <= 1
        prevButton.isHidden = single
        nextButton.isHidden = single
    }

    private func showImage() {
        guard images.indices.contains(index) else {
            counterLabel.text = "0/0"
            return
        }
        scrollView.setZoomScale(1, animated: false)
        imageView.setImage(url: images[index].flatMap(URL.init(string:)))
        counterLabel.text = "\(index + 1)/\(images.count)"
        prevButton.isEnabled = index > 0
        nextButton.isEnabled = index < images.count - 1
        prevButton.alpha = prevButton.isEnabled ? 1 : 0.35
        nextButton.alpha = nextButton.isEnabled ? 1 : 0.35
    }

    @objc private func prevTapped() {
        guard index > 0 else { return }
        index -= 1
        showImage()
    }

    @objc private func nextTapped() {
        guard index < images.count - 1 else { return }
        index += 1
        showImage()
    }
}

extension PhotoBrowserViewController: UIScrollViewDelegate {

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }
}
