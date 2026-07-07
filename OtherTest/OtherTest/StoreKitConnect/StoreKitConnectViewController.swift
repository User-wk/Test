//
//  StoreKitConnectViewController.swift
//  OtherTest
//
//  Created by Codex on 2026/7/6.
//

import UIKit
import SnapKit
import StoreKit

private enum ConnectSubscriptionPlan: String, CaseIterable {
    case monthly = "123456"
    case yearly = "456789"

    var fallbackTitle: String {
        switch self {
        case .monthly:
            return "月订阅"
        case .yearly:
            return "年订阅"
        }
    }

    var descriptionText: String {
        switch self {
        case .monthly:
            return "App Store Connect 月订阅案例"
        case .yearly:
            return "App Store Connect 年订阅案例"
        }
    }
}

private struct ConnectProductItem {
    let id: String
    let name: String
    let price: String
    let productDescription: String
    let product: Product?
    let isActive: Bool
    let isBlocked: Bool
}

final class StoreKitConnectViewController: UIViewController {

    private let titleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 28, weight: .bold)
        label.textColor = .label
        label.text = "StoreKit Connect"
        return label
    }()

    private let subtitleLabel: UILabel = {
        let label = UILabel()
        label.font = .systemFont(ofSize: 15, weight: .regular)
        label.textColor = .secondaryLabel
        label.numberOfLines = 0
        label.text = "演示从 App Store Connect 在线拉取订阅商品。运行前请关闭本地 .storekit 配置，并使用 Sandbox Apple ID 测试。"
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
        collectionView.register(StoreKitConnectCardCell.self, forCellWithReuseIdentifier: StoreKitConnectCardCell.reuseIdentifier)
        return collectionView
    }()

    private var productsByID: [String: Product] = [:]
    private var activeProductIDs: Set<String> = []
    private var productItems: [ConnectProductItem] = []
    private var appDidBecomeActiveObserver: NSObjectProtocol?

    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        makeConstraints()
        observeAppDidBecomeActive()

        Task {
            await loadProducts()
        }
    }

    deinit {
        if let observer = appDidBecomeActiveObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    private func installUI() {
        title = "StoreKit Connect"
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

    private func observeAppDidBecomeActive() {
        appDidBecomeActiveObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task {
                await self.refreshActiveSubscriptions()
                await self.rebuildItems()
            }
        }
    }

    private func loadProducts() async {
        rebuildItems()

        do {
            let products = try await Product.products(for: ConnectSubscriptionPlan.allCases.map(\.rawValue))
            productsByID = Dictionary(uniqueKeysWithValues: products.map { ($0.id, $0) })
            await refreshActiveSubscriptions()
            rebuildItems()

            for item in productItems {
                printConnectLog("商品加载成功：\(item.name) | \(item.id) | \(item.price)")
            }
        } catch {
            printConnectLog("在线商品加载失败：\(error.localizedDescription)")
        }
    }

    private func refreshActiveSubscriptions() async {
        let currentProductIDs = Set(ConnectSubscriptionPlan.allCases.map(\.rawValue))
        var nextActiveProductIDs: Set<String> = []

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard currentProductIDs.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }
            if let expirationDate = transaction.expirationDate, expirationDate <= Date() {
                continue
            }

            nextActiveProductIDs.insert(transaction.productID)

            if let expirationDate = transaction.expirationDate {
                printConnectLog("检测到有效订阅：\(transaction.productID)，到期时间 \(Self.dateFormatter.string(from: expirationDate))")
            } else {
                printConnectLog("检测到有效订阅：\(transaction.productID)")
            }
        }

        activeProductIDs = nextActiveProductIDs
    }

    private func rebuildItems() {
        let hasActiveSubscription = activeProductIDs.isEmpty == false

        productItems = ConnectSubscriptionPlan.allCases.map { plan in
            let product = productsByID[plan.rawValue]
            return ConnectProductItem(
                id: plan.rawValue,
                name: product?.displayName ?? plan.fallbackTitle,
                price: product?.displayPrice ?? "",
                productDescription: plan.descriptionText,
                product: product,
                isActive: activeProductIDs.contains(plan.rawValue),
                isBlocked: hasActiveSubscription
            )
        }

        collectionView.reloadData()
    }

    private func purchase(item: ConnectProductItem) async {
        if item.isActive {
            printConnectLog("当前订阅仍在有效期内，不能重复购买：\(item.name)")
            return
        }

        if item.isBlocked {
            printConnectLog("当前已有有效订阅，不能重复购买同组商品：\(item.name)")
            return
        }

        guard let product = item.product else {
            printConnectLog("商品尚未加载成功，无法购买：\(item.id)")
            return
        }

        do {
            printConnectLog("开始购买：\(item.name)")
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                let transaction = try requireVerified(verification)
                printConnectLog("购买成功，transactionId=\(transaction.id)，productId=\(transaction.productID)")

                if let expirationDate = transaction.expirationDate {
                    printConnectLog("到期时间：\(Self.dateFormatter.string(from: expirationDate))")
                }

                await transaction.finish()
                await refreshActiveSubscriptions()
                rebuildItems()
                printConnectLog("事务已 finish。")
            case .pending:
                printConnectLog("购买待处理：\(item.name)")
            case .userCancelled:
                printConnectLog("用户取消了购买：\(item.name)")
            @unknown default:
                printConnectLog("收到未知购买结果：\(item.name)")
            }
        } catch {
            printConnectLog("购买失败：\(item.name) | \(error.localizedDescription)")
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

    private func printConnectLog(_ message: String) {
        print("[StoreKitConnect] \(message)")
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
}

extension StoreKitConnectViewController: UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        productItems.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        guard let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: StoreKitConnectCardCell.reuseIdentifier,
            for: indexPath
        ) as? StoreKitConnectCardCell else {
            return UICollectionViewCell()
        }

        cell.configure(with: productItems[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let item = productItems[indexPath.item]
        Task {
            await purchase(item: item)
        }
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
        let horizontalInsets: CGFloat = 16 + 16
        let interItemSpacing: CGFloat = 12
        let width = floor((collectionView.bounds.width - horizontalInsets - interItemSpacing) / 2)
        return CGSize(width: width, height: width)
    }
}

private final class StoreKitConnectCardCell: UICollectionViewCell {

    static let reuseIdentifier = "StoreKitConnectCardCell"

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

    func configure(with item: ConnectProductItem) {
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
