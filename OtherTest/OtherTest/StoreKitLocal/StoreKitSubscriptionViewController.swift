//
//  StoreKitSubscriptionViewController.swift
//  OtherTest
//
//  Created by Codex on 2026/7/3.
//

import UIKit
import SnapKit
import StoreKit

private struct StoreKitConfigFile {
    let products: [ParsedStoreKitProduct]

    init(data: Data, preferredLocale: String) throws {
        let jsonObject = try JSONSerialization.jsonObject(with: data)
        guard let root = jsonObject as? [String: Any] else {
            products = []
            return
        }

        var parsedProducts: [ParsedStoreKitProduct] = []

        if let groups = root["subscriptionGroups"] as? [[String: Any]] {
            for group in groups {
                let groupID = group["id"] as? String
                let subscriptions = group["subscriptions"] as? [[String: Any]] ?? []
                for dictionary in subscriptions {
                    if let product = Self.makeProduct(from: dictionary,preferredLocale: preferredLocale,groupID: groupID) {
                        parsedProducts.append(product)
                    }
                }
            }
        }

        if let products = root["products"] as? [[String: Any]] {
            for dictionary in products {
                if let product = Self.makeProduct(from: dictionary,preferredLocale: preferredLocale,groupID: nil) {
                    parsedProducts.append(product)
                }
            }
        }

        self.products = parsedProducts
    }

    private static func makeProduct(from dictionary: [String: Any],preferredLocale: String,groupID: String?) -> ParsedStoreKitProduct? {
        guard let productID = dictionary["productID"] as? String else { return nil }

        let price = dictionary["displayPrice"] as? String ?? ""
        let localization = bestLocalization(from: dictionary["localizations"] as? [[String: Any]] ?? [],preferredLocale: preferredLocale,fallbackDisplayName: productID)

        return ParsedStoreKitProduct(
            productID: productID,
            displayName: localization.displayName,
            displayPrice: price,
            descriptionText: localization.description.trimmingCharacters(in: .whitespacesAndNewlines),
            groupID: groupID
        )
    }

    private static func bestLocalization(from localizations: [[String: Any]],preferredLocale: String,fallbackDisplayName: String) -> (displayName: String, description: String) {
        if let exactMatch = localizations.first(where: { ($0["locale"] as? String) == preferredLocale }) {
            return (
                exactMatch["displayName"] as? String ?? fallbackDisplayName,
                exactMatch["description"] as? String ?? ""
            )
        }

        let normalizedPreferredLocale = preferredLocale.replacingOccurrences(of: "-", with: "_").lowercased()
        let preferredLanguageCode = normalizedPreferredLocale.split(separator: "_").first.map(String.init)
        if let preferredLanguageCode,
           let languageMatch = localizations.first(where: {
               (($0["locale"] as? String) ?? "")
                   .replacingOccurrences(of: "-", with: "_")
                   .lowercased()
                   .hasPrefix(preferredLanguageCode)
           }) {
            return (
                languageMatch["displayName"] as? String ?? fallbackDisplayName,
                languageMatch["description"] as? String ?? ""
            )
        }

        if let first = localizations.first {
            return (
                first["displayName"] as? String ?? fallbackDisplayName,
                first["description"] as? String ?? ""
            )
        }

        return (fallbackDisplayName, "")
    }
}

private struct StoreKitProductItem {
    let id: String
    let name: String
    let price: String
    let productDescription: String
    let product: Product?
    let groupID: String?
    let isActive: Bool
    let isBlocked: Bool
}

final class StoreKitSubscriptionViewController: UIViewController {

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 28, weight: .bold)
        label.textColor = .label
        label.text = "StoreKit 商品列表"
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "商品名称、价格和描述都来自 .storekit 文件。点击某个商品卡片即可发起购买，日志打印到 Xcode 控制台。"
        return label
    }()

    private lazy var collectionView: UICollectionView = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .vertical
        layout.minimumLineSpacing = 12
        layout.minimumInteritemSpacing = 12
        layout.sectionInset = UIEdgeInsets(top: 0, left: 16, bottom: 24, right: 16)

        let collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        collectionView.backgroundColor = .clear
        collectionView.alwaysBounceVertical = true
        collectionView.showsVerticalScrollIndicator = false
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(StoreKitProductCardCell.self, forCellWithReuseIdentifier: StoreKitProductCardCell.reuseIdentifier)
        return collectionView
    }()

    private var parsedProducts: [ParsedStoreKitProduct] = []
    
    private var productsByID: [String: Product] = [:]
    
    private var activeProductIDs: Set<String> = []
    
    private var activeGroupIDs: Set<String> = []
    
    private var productItems: [StoreKitProductItem] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()

        Task {
            await loadProducts()
        }
    }

    private func installUI() {
        title = "StoreKit"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        [titleLabel, subtitleLabel, collectionView].forEach(view.addSubview)
    }

    private func makeConstraints() {
        titleLabel.snp.makeConstraints { make in
            make.top.equalTo(view.safeAreaLayoutGuide).offset(24)
            make.left.right.equalToSuperview().inset(24)
        }

        subtitleLabel.snp.makeConstraints { make in
            make.top.equalTo(titleLabel.snp.bottom).offset(10)
            make.left.right.equalToSuperview().inset(24)
        }

        collectionView.snp.makeConstraints { make in
            make.top.equalTo(subtitleLabel.snp.bottom).offset(24)
            make.left.right.bottom.equalTo(view.safeAreaLayoutGuide)
        }
    }

    private func loadProducts() async {
        let configurationProducts = loadProductsFromStoreKitFile()
        parsedProducts = configurationProducts

        guard configurationProducts.isEmpty == false else {
            parsedProducts = []
            productsByID = [:]
            activeProductIDs = []
            activeGroupIDs = []
            productItems = []
            collectionView.reloadData()
            printStoreKitLog("未从 .storekit 文件解析到商品。")
            return
        }

        rebuildProductItems()

        do {
            let liveProducts = try await Product.products(for: configurationProducts.map(\.productID))
            productsByID = Dictionary(uniqueKeysWithValues: liveProducts.map { ($0.id, $0) })
            await refreshActiveSubscriptionStatus()
            rebuildProductItems()
        } catch {
            printStoreKitLog("StoreKit 商品对象加载失败：\(error.localizedDescription)")
        }
    }


    private func purchase(productItem: StoreKitProductItem) async {
        if productItem.isActive {
            printStoreKitLog("当前订阅仍在有效期内，不能重复购买：\(productItem.name)")
            return
        }

        if let groupID = productItem.groupID, activeGroupIDs.contains(groupID) {
            printStoreKitLog("当前订阅组仍有有效商品，暂不重复购买：\(productItem.name)")
            return
        }

        guard let product = productItem.product else {
            printStoreKitLog("商品尚未完成 StoreKit 加载，无法购买：\(productItem.name)")
            return
        }

        do {
            printStoreKitLog("开始购买：\(productItem.name)")
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                let transaction = try requireVerified(verification)
                printStoreKitLog("购买成功，transactionId=\(transaction.id)，productId=\(transaction.productID)")

                if let expirationDate = transaction.expirationDate {
                    printStoreKitLog("到期时间：\(Self.dateFormatter.string(from: expirationDate))")
                }

                await transaction.finish()
                activeProductIDs.insert(productItem.id)
                if let groupID = productItem.groupID {
                    activeGroupIDs.insert(groupID)
                }
                rebuildProductItems()
                printStoreKitLog("事务已 finish。")
            case .pending:
                printStoreKitLog("购买待处理：\(productItem.name)")
            case .userCancelled:
                printStoreKitLog("用户取消了购买：\(productItem.name)")
            @unknown default:
                printStoreKitLog("收到未知购买结果：\(productItem.name)")
            }
        } catch {
            printStoreKitLog("购买失败：\(productItem.name) | \(error.localizedDescription)")
        }
    }

    private func requireVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .verified(let value):
            return value
        case .unverified(_, let error):
            throw error
        }
    }

    private func printStoreKitLog(_ message: String) {
        print("[StoreKit] \(message)")
    }

    private func refreshActiveSubscriptionStatus() async {
        let currentProductIDs = Set(parsedProducts.map(\.productID))
        var groupIDsByProductID: [String: String] = [:]
        for parsedProduct in parsedProducts {
            if let groupID = parsedProduct.groupID {
                groupIDsByProductID[parsedProduct.productID] = groupID
            }
        }
        var nextActiveProductIDs: Set<String> = []
        var nextActiveGroupIDs: Set<String> = []

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard currentProductIDs.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }
            if let expirationDate = transaction.expirationDate, expirationDate <= Date() {
                continue
            }

            nextActiveProductIDs.insert(transaction.productID)
            if let groupID = groupIDsByProductID[transaction.productID] {
                nextActiveGroupIDs.insert(groupID)
            }

            if let expirationDate = transaction.expirationDate {
                printStoreKitLog("检测到有效订阅：\(transaction.productID)，到期时间 \(Self.dateFormatter.string(from: expirationDate))")
            } else {
                printStoreKitLog("检测到有效订阅：\(transaction.productID)")
            }
        }

        activeProductIDs = nextActiveProductIDs
        activeGroupIDs = nextActiveGroupIDs
    }

    private func rebuildProductItems() {
        productItems = parsedProducts.map { parsedProduct in
            StoreKitProductItem(
                id: parsedProduct.productID,
                name: parsedProduct.displayName,
                price: parsedProduct.displayPrice,
                productDescription: parsedProduct.descriptionText,
                product: productsByID[parsedProduct.productID],
                groupID: parsedProduct.groupID,
                isActive: activeProductIDs.contains(parsedProduct.productID),
                isBlocked: activeProductIDs.contains(parsedProduct.productID)
                    || (parsedProduct.groupID.map { activeGroupIDs.contains($0) } ?? false)
            )
        }
        collectionView.reloadData()
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
    
    private func loadProductsFromStoreKitFile() -> [ParsedStoreKitProduct] {
        guard let fileURL = findStoreKitFileURL() else {
            printStoreKitLog("未找到 TestProduct.storekit 文件。")
            return []
        }

        do {
            let data = try Data(contentsOf: fileURL)
            let configuration = try StoreKitConfigFile(data: data, preferredLocale: Locale.current.identifier)
            return configuration.products
        } catch {
            printStoreKitLog(".storekit 文件解析失败：\(error.localizedDescription)")
            return []
        }
    }

    private func findStoreKitFileURL() -> URL? {
        if let url = Bundle.main.url(forResource: "TestProduct", withExtension: "storekit", subdirectory: "StoreKitLocal") {
            return url
        }

        if let url = Bundle.main.url(forResource: "TestProduct", withExtension: "storekit") {
            return url
        }

        return Bundle.main.urls(forResourcesWithExtension: "storekit", subdirectory: nil)?.first
    }

}

extension StoreKitSubscriptionViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        productItems.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: StoreKitProductCardCell.reuseIdentifier,
            for: indexPath
        ) as? StoreKitProductCardCell else {
            return UICollectionViewCell()
        }

        cell.configure(with: productItems[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let productItem = productItems[indexPath.item]
        Task {
            await purchase(productItem: productItem)
        }
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let horizontalInsets: CGFloat = 16 + 16
        let interItemSpacing: CGFloat = 12
        let width = floor((collectionView.bounds.width - horizontalInsets - interItemSpacing) / 2)
        return CGSize(width: width, height: width)
    }
}


//MARK: -

private final class StoreKitProductCardCell: UICollectionViewCell {

    static let reuseIdentifier = "StoreKitProductCardCell"

    private let cardView: UIView = {
        let view = UIView()
        view.backgroundColor = .secondarySystemBackground
        view.layer.cornerRadius = 24
        return view
    }()

    private let nameLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 18, weight: .bold)
        label.textColor = .label
        label.numberOfLines = 2
        return label
    }()

    private let priceLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 16, weight: .semibold)
        label.textColor = .systemBlue
        label.textAlignment = .left
        return label
    }()

    private let descriptionLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 14, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        return label
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        installUI()
        makeConstraints()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with item: StoreKitProductItem) {
        nameLabel.text = item.name
        priceLabel.text = item.price
        descriptionLabel.text = item.productDescription
        cardView.alpha = item.isBlocked ? 0.6 : 1.0
        cardView.layer.borderWidth = item.isBlocked ? 1 : 0
        cardView.layer.borderColor = item.isBlocked ? UIColor.systemGray4.cgColor : UIColor.clear.cgColor
    }

    private func installUI() {
        contentView.backgroundColor = .clear
        contentView.addSubview(cardView)
        [nameLabel, priceLabel, descriptionLabel].forEach(cardView.addSubview)
    }

    private func makeConstraints() {
        cardView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        nameLabel.snp.makeConstraints { make in
            make.top.left.equalToSuperview().inset(18)
            make.right.equalToSuperview().offset(-18)
        }

        priceLabel.snp.makeConstraints { make in
            make.top.equalTo(nameLabel.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(18)
        }

        descriptionLabel.snp.makeConstraints { make in
            make.top.equalTo(priceLabel.snp.bottom).offset(12)
            make.left.right.equalToSuperview().inset(18)
            make.bottom.equalToSuperview().offset(-18)
        }
    }
}

private struct ParsedStoreKitProduct {
    let productID: String
    let displayName: String
    let displayPrice: String
    let descriptionText: String
    let groupID: String?
}
