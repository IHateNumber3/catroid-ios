import UIKit

/// Native iOS home screen following the Android Pocket Code landing-page structure:
/// current-project hero, recent local projects, featured projects and community categories.
public final class MainMenuViewController: UIViewController {
    private let scrollView = UIScrollView()
    private let contentStack = UIStackView()
    private let heroImage = UIImageView()
    private let heroShade = UIView()
    private let heroTitle = UILabel()
    private let recentRow = UIStackView()
    private let featuredRow = UIStackView()
    private let categoryColumn = UIStackView()
    private let communityStatusLabel = UILabel()
    private var communityResponsesCompleted = 0
    private let createButton = UIButton(type: .system)
    private var recentNames: [String] = []
    private var heroProject: String?
    private var featured: [FeaturedCommunityProject] = []
    private var categories: [CommunityProjectCategory] = []

    public override func viewDidLoad() {
        super.viewDidLoad()
        CatroidMaterial3.apply(to: self, title: "Pocket Code")
        title = "Pocket Code"
        navigationController?.navigationBar.prefersLargeTitles = false
        navigationItem.rightBarButtonItem = UIBarButtonItem(
            image: UIImage(systemName: "gearshape"), style: .plain,
            target: self, action: #selector(settingsTapped)
        )
        buildLayout()
        refreshProjects()
        loadCommunity()
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        refreshProjects()
    }

    private func buildLayout() {
        view.backgroundColor = CatroidMaterial3.background
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.contentInset.bottom = 88
        view.addSubview(scrollView)

        contentStack.axis = .vertical
        contentStack.alignment = .fill
        contentStack.spacing = 18
        contentStack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(contentStack)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            contentStack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 8),
            contentStack.leadingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.leadingAnchor),
            contentStack.trailingAnchor.constraint(equalTo: scrollView.frameLayoutGuide.trailingAnchor),
            contentStack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -20)
        ])

        buildHero()
        contentStack.addArrangedSubview(heroContainer)
        contentStack.addArrangedSubview(sectionHeader("Мои проекты", action: #selector(openProjects)))
        configureRow(recentRow)
        contentStack.addArrangedSubview(horizontalScroller(recentRow, height: 142))
        contentStack.addArrangedSubview(sectionHeader("Проекты сообщества", action: #selector(openCommunity)))
        configureRow(featuredRow)
        contentStack.addArrangedSubview(horizontalScroller(featuredRow, height: 214))
        contentStack.addArrangedSubview(sectionHeader("Сообщество"))
        categoryColumn.axis = .vertical
        categoryColumn.spacing = 18
        contentStack.addArrangedSubview(categoryColumn)

        communityStatusLabel.font = .preferredFont(forTextStyle: .subheadline)
        communityStatusLabel.textColor = CatroidMaterial3.onSurfaceVariant
        communityStatusLabel.numberOfLines = 0
        communityStatusLabel.text = "Загружаем проекты сообщества…"
        communityStatusLabel.isHidden = false
        contentStack.addArrangedSubview(communityStatusLabel)

        createButton.translatesAutoresizingMaskIntoConstraints = false
        createButton.setImage(UIImage(systemName: "plus"), for: .normal)
        createButton.tintColor = CatroidMaterial3.onPrimary
        createButton.backgroundColor = CatroidMaterial3.amber
        createButton.layer.cornerRadius = 28
        createButton.layer.shadowColor = UIColor.black.cgColor
        createButton.layer.shadowOpacity = 0.28
        createButton.layer.shadowRadius = 8
        createButton.layer.shadowOffset = CGSize(width: 0, height: 4)
        createButton.accessibilityLabel = "Создать проект"
        createButton.addTarget(self, action: #selector(createProject), for: .touchUpInside)
        view.addSubview(createButton)
        NSLayoutConstraint.activate([
            createButton.widthAnchor.constraint(equalToConstant: 56),
            createButton.heightAnchor.constraint(equalToConstant: 56),
            createButton.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -18),
            createButton.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
    }

    private var heroContainer: UIView {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.clipsToBounds = true
        container.backgroundColor = CatroidMaterial3.surfaceContainer
        container.heightAnchor.constraint(equalToConstant: 280).isActive = true

        heroImage.translatesAutoresizingMaskIntoConstraints = false
        heroImage.contentMode = .scaleAspectFill
        heroImage.clipsToBounds = true
        heroImage.tintColor = CatroidMaterial3.primary
        heroImage.image = UIImage(systemName: "puzzlepiece.extension")
        heroImage.backgroundColor = CatroidMaterial3.surfaceContainer
        container.addSubview(heroImage)

        heroShade.translatesAutoresizingMaskIntoConstraints = false
        heroShade.backgroundColor = UIColor.black.withAlphaComponent(0.30)
        container.addSubview(heroShade)

        heroTitle.translatesAutoresizingMaskIntoConstraints = false
        heroTitle.font = .systemFont(ofSize: 21, weight: .bold)
        heroTitle.textColor = .white
        heroTitle.numberOfLines = 2
        container.addSubview(heroTitle)

        let edit = heroButton("pencil", title: "Редактировать", action: #selector(openHeroProject))
        let play = heroButton("play.fill", title: "Запустить", action: #selector(playHeroProject))
        let actions = UIStackView(arrangedSubviews: [edit, play])
        actions.axis = .horizontal
        actions.spacing = 12
        actions.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(actions)

        NSLayoutConstraint.activate([
            heroImage.topAnchor.constraint(equalTo: container.topAnchor),
            heroImage.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            heroImage.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            heroImage.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            heroShade.topAnchor.constraint(equalTo: container.topAnchor),
            heroShade.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            heroShade.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            heroShade.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            heroTitle.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            heroTitle.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -20),
            heroTitle.bottomAnchor.constraint(equalTo: actions.topAnchor, constant: -14),
            actions.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 16),
            actions.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -16),
            actions.heightAnchor.constraint(equalToConstant: 44)
        ])
        return container
    }

    private func heroButton(_ symbol: String, title: String, action: Selector) -> UIButton {
        var config = UIButton.Configuration.filled()
        config.image = UIImage(systemName: symbol)
        config.title = title
        config.imagePadding = 8
        config.cornerStyle = .medium
        config.baseBackgroundColor = CatroidMaterial3.surface
        config.baseForegroundColor = CatroidMaterial3.onSurface
        let button = UIButton(configuration: config)
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func sectionHeader(_ title: String, action: Selector? = nil) -> UIView {
        let container = UIView()
        let label = UILabel()
        label.text = title
        label.font = .systemFont(ofSize: 20, weight: .semibold)
        label.textColor = CatroidMaterial3.onSurface
        label.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 20),
            label.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -4)
        ])
        if let action {
            let button = UIButton(type: .system)
            button.setImage(UIImage(systemName: "arrow.right"), for: .normal)
            button.tintColor = CatroidMaterial3.primary
            button.addTarget(self, action: action, for: .touchUpInside)
            button.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(button)
            NSLayoutConstraint.activate([
                button.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),
                button.centerYAnchor.constraint(equalTo: label.centerYAnchor),
                button.widthAnchor.constraint(equalToConstant: 32),
                button.heightAnchor.constraint(equalToConstant: 32),
                label.trailingAnchor.constraint(lessThanOrEqualTo: button.leadingAnchor, constant: -8)
            ])
        }
        return container
    }

    private func configureRow(_ row: UIStackView) {
        row.axis = .horizontal
        row.alignment = .top
        row.spacing = 12
    }

    private func horizontalScroller(_ row: UIStackView, height: CGFloat) -> UIScrollView {
        let scroller = UIScrollView()
        scroller.translatesAutoresizingMaskIntoConstraints = false
        scroller.showsHorizontalScrollIndicator = false
        scroller.alwaysBounceHorizontal = true
        row.translatesAutoresizingMaskIntoConstraints = false
        scroller.addSubview(row)
        NSLayoutConstraint.activate([
            scroller.heightAnchor.constraint(equalToConstant: height),
            row.topAnchor.constraint(equalTo: scroller.contentLayoutGuide.topAnchor),
            row.bottomAnchor.constraint(equalTo: scroller.contentLayoutGuide.bottomAnchor),
            row.leadingAnchor.constraint(equalTo: scroller.contentLayoutGuide.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: scroller.contentLayoutGuide.trailingAnchor, constant: -14),
            row.heightAnchor.constraint(equalTo: scroller.frameLayoutGuide.heightAnchor)
        ])
        return scroller
    }

    private func refreshProjects() {
        let names = ProjectStore.projectNames()
        recentNames = names.map { name in
            let date = (try? ProjectStore.directoryURL(for: name)
                .resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return (name, date)
        }.sorted { $0.1 > $1.1 }.map { $0.0 }
        heroProject = recentNames.first
        heroTitle.text = heroProject ?? "Создай свой первый проект"
        heroImage.image = heroProject.flatMap { screenshot(for: $0) }
            ?? UIImage(systemName: "puzzlepiece.extension")
        heroTitle.textColor = heroProject == nil ? CatroidMaterial3.onSurface : .white
        heroShade.backgroundColor = heroProject == nil
            ? CatroidMaterial3.surfaceContainer.withAlphaComponent(0.55)
            : UIColor.black.withAlphaComponent(0.30)
        rebuildRecentRow()
    }

    private func rebuildRecentRow() {
        clearStack(recentRow)
        guard !recentNames.isEmpty else {
            let label = UILabel()
            label.text = "Здесь появятся твои недавние проекты"
            label.textColor = CatroidMaterial3.onSurfaceVariant
            label.font = .preferredFont(forTextStyle: .subheadline)
            recentRow.addArrangedSubview(label)
            return
        }
        for name in recentNames.prefix(10) {
            let card = UIStackView()
            card.axis = .vertical
            card.alignment = .center
            card.spacing = 6
            card.widthAnchor.constraint(equalToConstant: 104).isActive = true

            let imageButton = UIButton(type: .custom)
            imageButton.backgroundColor = CatroidMaterial3.surfaceContainer
            imageButton.layer.cornerRadius = 10
            imageButton.clipsToBounds = true
            imageButton.imageView?.contentMode = .scaleAspectFill
            imageButton.setImage(screenshot(for: name) ?? UIImage(systemName: "puzzlepiece.extension"), for: .normal)
            imageButton.tintColor = CatroidMaterial3.primary
            imageButton.addAction(UIAction { [weak self] _ in self?.openProject(name) }, for: .touchUpInside)

            let label = UILabel()
            label.text = name
            label.font = .systemFont(ofSize: 12, weight: .medium)
            label.textColor = CatroidMaterial3.onSurface
            label.textAlignment = .center
            label.numberOfLines = 2
            label.lineBreakMode = .byTruncatingTail

            card.addArrangedSubview(imageButton)
            card.addArrangedSubview(label)
            NSLayoutConstraint.activate([
                imageButton.widthAnchor.constraint(equalToConstant: 100),
                imageButton.heightAnchor.constraint(equalToConstant: 100)
            ])
            recentRow.addArrangedSubview(card)
        }
    }

    private func screenshot(for name: String) -> UIImage? {
        let directory = ProjectStore.directoryURL(for: name)
        let manager = FileManager.default
        var candidates = [
            directory.appendingPathComponent("manual_screenshot.png"),
            directory.appendingPathComponent("automatic_screenshot.png")
        ]
        if let children = try? manager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]
        ) {
            for child in children where (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                candidates.append(child.appendingPathComponent("manual_screenshot.png"))
                candidates.append(child.appendingPathComponent("automatic_screenshot.png"))
            }
        }
        let existing = candidates.filter { manager.fileExists(atPath: $0.path) }
        let selected = existing.sorted { lhs, rhs in
            let lhsManual = lhs.lastPathComponent == "manual_screenshot.png"
            let rhsManual = rhs.lastPathComponent == "manual_screenshot.png"
            if lhsManual != rhsManual { return lhsManual }
            let leftDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let rightDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return leftDate > rightDate
        }.first
        return selected.flatMap { UIImage(contentsOfFile: $0.path) }
    }

    private func loadCommunity() {
        let base = URL(string: "https://share.catrob.at/app/")!
        communityResponsesCompleted = 0
        fetch([FeaturedCommunityProject].self, url: apiURL("projects/featured", base: base, featured: true)) { [weak self] result in
            guard let self else { return }
            if let result { self.featured = result; self.rebuildFeaturedRow() }
            self.communityResponsesCompleted += 1
            self.updateCommunityStatus()
        }
        fetch([CommunityProjectCategory].self, url: apiURL("projects/categories", base: base, featured: false)) { [weak self] result in
            guard let self else { return }
            if let result { self.categories = result; self.rebuildCategories() }
            self.communityResponsesCompleted += 1
            self.updateCommunityStatus()
        }
    }

    private func apiURL(_ path: String, base: URL, featured: Bool) -> URL {
        var components = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "max_version", value: "1.14"),
            URLQueryItem(name: "flavor", value: "pocketcode")
        ]
        if featured {
            components.queryItems?.append(contentsOf: [
                URLQueryItem(name: "platform", value: "android"),
                URLQueryItem(name: "limit", value: "20"),
                URLQueryItem(name: "offset", value: "0")
            ])
        }
        return components.url!
    }

    private func fetch<T: Decodable>(_ type: T.Type, url: URL, completion: @escaping (T?) -> Void) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        request.setValue(Locale.current.languageCode ?? "en", forHTTPHeaderField: "Accept-Language")
        URLSession.shared.dataTask(with: request) { data, response, error in
            guard error == nil, let response = response as? HTTPURLResponse,
                  (200...299).contains(response.statusCode), let data,
                  let decoder = JSONDecoder().withSnakeCaseConversion,
                  let value = try? decoder.decode(T.self, from: data) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            DispatchQueue.main.async { completion(value) }
        }.resume()
    }

    private func rebuildFeaturedRow() {
        clearStack(featuredRow)
        for project in featured.prefix(20) {
            featuredRow.addArrangedSubview(remoteCard(
                title: project.name, subtitle: project.author, imageURL: project.featuredImage,
                width: 268, imageHeight: 160
            ) { [weak self] in self?.openWeb(project.projectUrl) })
        }
    }

    private func rebuildCategories() {
        clearStack(categoryColumn)
        for category in categories {
            let section = UIStackView()
            section.axis = .vertical
            section.spacing = 8

            let heading = UIButton(type: .system)
            heading.contentHorizontalAlignment = .leading
            heading.titleLabel?.font = .systemFont(ofSize: 18, weight: .semibold)
            heading.setTitle(category.name + "  ›", for: .normal)
            heading.setTitleColor(CatroidMaterial3.onSurface, for: .normal)
            heading.contentEdgeInsets = UIEdgeInsets(top: 8, left: 20, bottom: 8, right: 20)
            heading.addAction(UIAction { [weak self] _ in
                self?.openWeb("https://catrobat.org/docs/#home-projects__\(category.type)")
            }, for: .touchUpInside)
            section.addArrangedSubview(heading)

            let row = UIStackView()
            configureRow(row)
            for project in category.projectsList.prefix(12) {
                row.addArrangedSubview(remoteCard(
                    title: project.name, subtitle: project.author, imageURL: project.screenshotSmall,
                    width: 116, imageHeight: 92
                ) { [weak self] in self?.openWeb(project.projectURL) })
            }
            section.addArrangedSubview(horizontalScroller(row, height: 150))
            categoryColumn.addArrangedSubview(section)
        }
    }

    private func remoteCard(
        title: String, subtitle: String, imageURL: String,
        width: CGFloat, imageHeight: CGFloat, onTap: @escaping () -> Void
    ) -> UIView {
        let card = UIStackView()
        card.axis = .vertical
        card.spacing = 5
        card.widthAnchor.constraint(equalToConstant: width).isActive = true

        let image = UIImageView()
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 10
        image.backgroundColor = CatroidMaterial3.surfaceContainer
        image.image = UIImage(systemName: "photo")
        image.tintColor = CatroidMaterial3.primary
        image.accessibilityIdentifier = imageURL
        image.heightAnchor.constraint(equalToConstant: imageHeight).isActive = true
        loadImage(imageURL, into: image)

        let hitTarget = UIButton(type: .custom)
        hitTarget.addAction(UIAction { _ in onTap() }, for: .touchUpInside)
        hitTarget.accessibilityLabel = title
        let imageWrapper = UIView()
        imageWrapper.addSubview(image)
        imageWrapper.addSubview(hitTarget)
        image.translatesAutoresizingMaskIntoConstraints = false
        hitTarget.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            image.topAnchor.constraint(equalTo: imageWrapper.topAnchor),
            image.leadingAnchor.constraint(equalTo: imageWrapper.leadingAnchor),
            image.trailingAnchor.constraint(equalTo: imageWrapper.trailingAnchor),
            image.bottomAnchor.constraint(equalTo: imageWrapper.bottomAnchor),
            hitTarget.topAnchor.constraint(equalTo: imageWrapper.topAnchor),
            hitTarget.leadingAnchor.constraint(equalTo: imageWrapper.leadingAnchor),
            hitTarget.trailingAnchor.constraint(equalTo: imageWrapper.trailingAnchor),
            hitTarget.bottomAnchor.constraint(equalTo: imageWrapper.bottomAnchor),
            imageWrapper.heightAnchor.constraint(equalToConstant: imageHeight)
        ])

        let name = UILabel()
        name.text = title
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        name.textColor = CatroidMaterial3.onSurface
        name.numberOfLines = 1
        name.lineBreakMode = .byTruncatingTail
        let author = UILabel()
        author.text = subtitle
        author.font = .systemFont(ofSize: 11)
        author.textColor = CatroidMaterial3.onSurfaceVariant
        author.numberOfLines = 1
        author.lineBreakMode = .byTruncatingTail
        card.addArrangedSubview(imageWrapper)
        card.addArrangedSubview(name)
        card.addArrangedSubview(author)
        return card
    }

    private func loadImage(_ value: String, into imageView: UIImageView) {
        guard let url = URL(string: value), url.scheme == "https" else { return }
        let expected = url.absoluteString
        URLSession.shared.dataTask(with: url) { [weak imageView] data, _, _ in
            guard let data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                guard imageView?.accessibilityIdentifier == expected else { return }
                imageView?.image = image
            }
        }.resume()
    }

    private func updateCommunityStatus() {
        let hasContent = !featured.isEmpty || !categories.isEmpty
        communityStatusLabel.isHidden = hasContent
        if !hasContent {
            communityStatusLabel.text = communityResponsesCompleted >= 2
                ? "Не удалось загрузить сообщество. Проверь подключение к интернету."
                : "Загружаем проекты сообщества…"
        }
    }

    private func clearStack(_ stack: UIStackView) {
        stack.arrangedSubviews.forEach {
            stack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
    }

    private func openProject(_ name: String) {
        guard let project = ProjectStore.load(name) else {
            showError("Не удалось открыть проект", message: "Файл проекта отсутствует или повреждён.")
            return
        }
        ProjectManager.shared.setCurrentProject(project)
        navigationController?.pushViewController(ProjectViewController(), animated: true)
    }

    @objc private func openHeroProject() {
        guard let name = heroProject else { createProject(); return }
        openProject(name)
    }

    @objc private func playHeroProject() {
        guard let name = heroProject, let project = ProjectStore.load(name), !project.sceneList.isEmpty else {
            showError("Нет проекта", message: "Сначала создай проект.")
            return
        }
        ProjectManager.shared.setCurrentProject(project)
        ProjectManager.shared.currentlyPlayingScene = ProjectManager.shared.startScene
        navigationController?.pushViewController(StageViewController(), animated: true)
    }

    @objc private func openProjects() {
        navigationController?.pushViewController(ProjectListViewController(), animated: true)
    }

    @objc private func createProject() {
        let controller = ProjectListViewController()
        controller.startWithCreateDialog = true
        navigationController?.pushViewController(controller, animated: true)
    }

    @objc private func openCommunity() {
        openWeb("https://share.catrob.at/app/")
    }

    @objc private func settingsTapped() {
        navigationController?.pushViewController(SettingsViewController(), animated: true)
    }

    private func openWeb(_ value: String) {
        guard let url = URL(string: value), url.scheme == "https" else { return }
        UIApplication.shared.open(url)
    }

    private func showError(_ title: String, message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "ОК", style: .default))
        present(alert, animated: true)
    }
}

private struct FeaturedCommunityProject: Decodable {
    let name: String
    let author: String
    let projectUrl: String
    let featuredImage: String
}

private struct CommunityProjectCategory: Decodable {
    let type: String
    let name: String
    let projectsList: [CommunityProject]
}

private struct CommunityProject: Decodable {
    let name: String
    let author: String
    let screenshotSmall: String
    let projectUrl: String
}

private extension JSONDecoder {
    var withSnakeCaseConversion: JSONDecoder {
        keyDecodingStrategy = .convertFromSnakeCase
        return self
    }
}
