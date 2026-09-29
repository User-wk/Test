//
//  DateLocalizationViewController.swift
//  OtherTest
//
//  Created by Codex on 2026/7/28.
//

import UIKit
import SnapKit

extension Date {
    /// Returns a localized history section title such as "Today", "Yesterday", or "Jul 20".
    func toShortHistoryString(locale: Locale = .current, relativeTo referenceDate: Date = Date(), calendar sourceCalendar: Calendar = .current) -> String {
        var calendar = sourceCalendar
        calendar.locale = locale

        if calendar.isDate(self, inSameDayAs: referenceDate) {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = locale
            formatter.dateTimeStyle = .named
            return formatter.localizedString(for: self, relativeTo: referenceDate)
        }

        if let yesterday = calendar.date(byAdding: .day, value: -1, to: referenceDate),
           calendar.isDate(self, inSameDayAs: yesterday) {
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = locale
            formatter.dateTimeStyle = .named
            return formatter.localizedString(for: self, relativeTo: referenceDate)
        }

        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: self)
    }
}

private enum DateDemoLanguage: Int, CaseIterable {
    case system
    case english
    case arabic
    case persian
    case polish
    case german
    case russian
    case french
    case frenchCanada
    case traditionalChinese
    case korean
    case dutch
    case simplifiedChinese

    var title: String {
        switch self {
        case .system:
            return "跟随系统"
        case .english:
            return "英文"
        case .arabic:
            return "阿拉伯语"
        case .persian:
            return "波斯语"
        case .polish:
            return "波兰语"
        case .german:
            return "德语"
        case .russian:
            return "俄语"
        case .french:
            return "法语"
        case .frenchCanada:
            return "法语（加拿大）"
        case .traditionalChinese:
            return "繁体中文"
        case .korean:
            return "韩语"
        case .dutch:
            return "荷兰语"
        case .simplifiedChinese:
            return "简体中文"
        }
    }

    var locale: Locale {
        switch self {
        case .system:
            return .current
        case .english:
            return Locale(identifier: "en")
        case .arabic:
            return Locale(identifier: "ar")
        case .persian:
            return Locale(identifier: "fa")
        case .polish:
            return Locale(identifier: "pl")
        case .german:
            return Locale(identifier: "de")
        case .russian:
            return Locale(identifier: "ru")
        case .french:
            return Locale(identifier: "fr")
        case .frenchCanada:
            return Locale(identifier: "fr_CA")
        case .traditionalChinese:
            return Locale(identifier: "zh-Hant")
        case .korean:
            return Locale(identifier: "ko")
        case .dutch:
            return Locale(identifier: "nl")
        case .simplifiedChinese:
            return Locale(identifier: "zh-Hans")
        }
    }
}

private struct DateHistoryItem {
    let title: String
    let date: Date
}

private struct DateHistorySection {
    let date: Date
    let items: [DateHistoryItem]
}

final class DateLocalizationViewController: UIViewController {

    private let referenceDate = Date()
    private var sections: [DateHistorySection] = []
    private var selectedLanguage: DateDemoLanguage = .system

    private let descriptionLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "切换语言，查看今天、昨天和更早日期的本地化显示。"
        return label
    }()

    private lazy var languageButton: UIButton = {
        var configuration = UIButton.Configuration.filled()
        configuration.title = selectedLanguage.title
        configuration.image = UIImage(systemName: "chevron.down")
        configuration.imagePlacement = .trailing
        configuration.imagePadding = 8
        configuration.baseForegroundColor = .label
        configuration.baseBackgroundColor = .secondarySystemGroupedBackground
        configuration.cornerStyle = .medium

        let button = UIButton(configuration: configuration)
        button.contentHorizontalAlignment = .leading
        button.showsMenuAsPrimaryAction = true
        return button
    }()

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.minimumLineSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 0, left: 20, bottom: 20, right: 20)
        layout.headerReferenceSize = CGSize(width: 0, height: 48)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(
            DateHistoryCell.self,
            forCellWithReuseIdentifier: DateHistoryCell.reuseIdentifier
        )
        collectionView.register(
            DateHistoryHeaderView.self,
            forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader,
            withReuseIdentifier: DateHistoryHeaderView.reuseIdentifier
        )
        return collectionView
    }()

    override func viewDidLoad() {
        super.viewDidLoad()
        buildDemoSections()
        installUI()
        makeConstraints()
        updateLanguageMenu()
    }

    private func installUI() {
        title = "日期多语言"
        view.backgroundColor = .systemGroupedBackground
        navigationItem.largeTitleDisplayMode = .never

        [descriptionLabel, languageButton, collectionView].forEach(view.addSubview)
    }

    private func makeConstraints() {
        descriptionLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(16)
            make.left.right.equalToSuperview().inset(20)
        }

        languageButton.snp.makeConstraints { make in
            make.top.equalTo(descriptionLabel.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(20)
            make.height.equalTo(44)
        }

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(languageButton.snp.bottom).offset(8)
            make.left.right.bottom.equalToSuperview()
        }
    }

    private func buildDemoSections() {
        let calendar = Calendar.current

        func date(dayOffset: Int, hour: Int, minute: Int) -> Date {
            let targetDay = calendar.date(byAdding: .day, value: dayOffset, to: referenceDate) ?? referenceDate
            return calendar.date(
                bySettingHour: hour,
                minute: minute,
                second: 0,
                of: targetDay
            ) ?? targetDay
        }

        let todayMorning = date(dayOffset: 0, hour: 9, minute: 49)
        let todayEarlier = date(dayOffset: 0, hour: 8, minute: 30)
        let yesterday = date(dayOffset: -1, hour: 14, minute: 49)
        let earlierDate = date(dayOffset: -8, hour: 20, minute: 49)

        sections = [
            DateHistorySection(
                date: todayMorning,
                items: [
                    DateHistoryItem(title: "History Item", date: todayMorning),
                    DateHistoryItem(title: "History Item", date: todayEarlier)
                ]
            ),
            DateHistorySection(
                date: yesterday,
                items: [DateHistoryItem(title: "History Item", date: yesterday)]
            ),
            DateHistorySection(
                date: earlierDate,
                items: [DateHistoryItem(title: "History Item", date: earlierDate)]
            )
        ]
    }

    private var selectedLocale: Locale {
        selectedLanguage.locale
    }

    private func localizedTime(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = selectedLocale
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter.string(from: date)
    }

    private func updateLanguageMenu() {
        let actions = DateDemoLanguage.allCases.map { language in
            UIAction(
                title: language.title,
                state: language == selectedLanguage ? .on : .off
            ) { [weak self] _ in
                self?.languageDidChange(to: language)
            }
        }

        languageButton.menu = UIMenu(title: "选择语言", children: actions)
        languageButton.configuration?.title = selectedLanguage.title
    }

    private func languageDidChange(to language: DateDemoLanguage) {
        selectedLanguage = language
        updateLanguageMenu()
        collectionView.reloadData()
    }
}

extension DateLocalizationViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    
    func numberOfSections(in collectionView: UICollectionView) -> Int {
        sections.count
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        sections[section].items.count
    }

    func collectionView(_ collectionView: UICollectionView,cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: DateHistoryCell.reuseIdentifier,for: indexPath) as? DateHistoryCell else {
            return UICollectionViewCell()
        }

        let item = sections[indexPath.section].items[indexPath.item]
        cell.configure(title: item.title, time: localizedTime(from: item.date))
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, viewForSupplementaryElementOfKind kind: String, at indexPath: IndexPath) -> UICollectionReusableView {
        guard kind == UICollectionView.elementKindSectionHeader,
              let header = collectionView.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: DateHistoryHeaderView.reuseIdentifier, for: indexPath) as? DateHistoryHeaderView else {
            return UICollectionReusableView()
        }

        let sectionDate = sections[indexPath.section].date
        let title = sectionDate.toShortHistoryString(locale: selectedLocale,relativeTo: referenceDate)
        header.configure(title: title)
        return header
    }

    func collectionView(_ collectionView: UICollectionView,layout collectionViewLayout: UICollectionViewLayout,sizeForItemAt indexPath: IndexPath) -> CGSize {
        CGSize(width: collectionView.bounds.width - 40, height: 84)
    }
}

private final class DateHistoryHeaderView: UICollectionReusableView {
    static let reuseIdentifier = "DateHistoryHeaderView"

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .title2)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .label
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        addSubview(titleLabel)
        titleLabel.snp.makeConstraints { make in
            make.left.right.equalToSuperview().inset(20)
            make.bottom.equalToSuperview().offset(-8)
        }
    }

    func configure(title: String) {
        titleLabel.text = title
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

private final class DateHistoryCell: UICollectionViewCell {
    static let reuseIdentifier = "DateHistoryCell"

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .label
        label.text = "History Item"
        return label
    }()

    private let timeLabel: UILabel = {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .secondaryLabel
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)

        contentView.backgroundColor = .secondarySystemGroupedBackground
        contentView.layer.cornerRadius = 22
        contentView.layer.cornerCurve = .continuous

        [titleLabel, timeLabel].forEach(contentView.addSubview)
        titleLabel.snp.makeConstraints { make in
            make.top.equalToSuperview().offset(17)
            make.left.right.equalToSuperview().inset(20)
        }
        timeLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(5)
            make.left.right.equalTo(titleLabel)
        }
    }

    func configure(title: String, time: String) {
        titleLabel.text = title
        timeLabel.text = time
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
