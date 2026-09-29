//
//  MoreMenuViewController.swift
//  OtherTest
//
//  Created by Codex on 2026/6/25.
//

import UIKit
import SnapKit

final class MoreMenuViewController: UIViewController {

    private let cardOpacity: CGFloat = 0.3

    private lazy var moreButton: UIButton = {
        let button = UIButton(type: .system)
        button.setTitle("More", for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        button.addTarget(self, action: #selector(handleMoreButtonTapped), for: .touchUpInside)
        return button
    }()

    private lazy var overlayView: UIControl = {
        let control = UIControl()
        control.backgroundColor = .clear
        control.alpha = 0
        control.isHidden = true
        control.addTarget(self, action: #selector(hideFloatingCard), for: .touchUpInside)
        return control
    }()

    private let floatingCardView: UIVisualEffectView = {
        let view = UIVisualEffectView(effect: UIBlurEffect(style: .regular))
        view.backgroundColor = UIColor.blue.withAlphaComponent(0.6)
        view.layer.cornerRadius = 20
        view.clipsToBounds = true
        return view
    }()

    private var isFloatingCardVisible = false

    override func viewDidLoad() {
        super.viewDidLoad()
        InstallUI()
        makeConstraints()
        updateFloatingCardAppearance()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        installMoreButtonIfNeeded()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        hideFloatingCard()
        removeMoreButtonIfNeeded()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if isFloatingCardVisible {
            updateFloatingCardPosition(animated: false)
        }
    }

    private func InstallUI() {
        title = "More Menu"
        view.backgroundColor = .systemBackground
        navigationItem.largeTitleDisplayMode = .never

        view.addSubview(overlayView)
        overlayView.addSubview(floatingCardView)
    }

    private func makeConstraints() {
        overlayView.snp.makeConstraints { make in
            make.edges.equalToSuperview()
        }

        floatingCardView.snp.makeConstraints { make in
            make.size.equalTo(CGSize(width: 340, height: 160))
            make.centerX.equalToSuperview()
            make.top.equalTo(overlayView.safeAreaLayoutGuide).offset(20)
            make.leading.greaterThanOrEqualTo(overlayView.safeAreaLayoutGuide).offset(16)
            make.trailing.lessThanOrEqualTo(overlayView.safeAreaLayoutGuide).offset(-16)
        }
    }

    private func installMoreButtonIfNeeded() {
        guard let navigationBar = navigationController?.navigationBar else { return }

        if moreButton.superview !== navigationBar {
            moreButton.removeFromSuperview()
            navigationBar.addSubview(moreButton)
            moreButton.snp.makeConstraints { make in
                make.trailing.equalTo(navigationBar.safeAreaLayoutGuide).offset(-12)
                make.bottom.equalToSuperview().offset(-8)
            }
        }
    }

    private func removeMoreButtonIfNeeded() {
        guard moreButton.superview != nil else { return }
        moreButton.removeFromSuperview()
    }

    private func updateFloatingCardPosition(animated: Bool) {
        guard overlayView.superview != nil else { return }

        navigationController?.navigationBar.layoutIfNeeded()
        overlayView.layoutIfNeeded()

        let anchorFrame = moreButton.convert(moreButton.bounds, to: overlayView)

        let usesTrailingAlignment = traitCollection.userInterfaceIdiom == .pad
        let animations = {
            self.floatingCardView.snp.remakeConstraints { make in
                make.size.equalTo(CGSize(width: 340, height: 160))
                make.leading.greaterThanOrEqualTo(self.overlayView.safeAreaLayoutGuide).offset(16)
                make.trailing.lessThanOrEqualTo(self.overlayView.safeAreaLayoutGuide).offset(-16)

                if usesTrailingAlignment {
                    make.top.equalToSuperview().offset(anchorFrame.maxY + 20)
                    make.trailing.equalTo(self.overlayView.safeAreaLayoutGuide).offset(-16)
                } else {
                    make.top.equalTo(self.overlayView.safeAreaLayoutGuide).offset(20)
                    make.centerX.equalToSuperview()
                }
            }
            self.overlayView.layoutIfNeeded()
        }

        if animated {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut]) {
                animations()
            }
        } else {
            animations()
        }
    }

    private func showFloatingCard() {
        updateFloatingCardPosition(animated: false)

        isFloatingCardVisible = true
        overlayView.isHidden = false
        overlayView.alpha = 1
        floatingCardView.alpha = 0
        floatingCardView.transform = CGAffineTransform(translationX: 0, y: -20)

        UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
            self.floatingCardView.alpha = 1
            self.floatingCardView.transform = .identity
        }
    }

    @objc
    private func hideFloatingCard() {
        guard isFloatingCardVisible else { return }

        isFloatingCardVisible = false
        UIView.animate(withDuration: 0.18, delay: 0, options: [.curveEaseIn]) {
            self.floatingCardView.alpha = 0
            self.floatingCardView.transform = CGAffineTransform(translationX: 0, y: -8)
        } completion: { _ in
            self.overlayView.isHidden = true
            self.overlayView.alpha = 0
            self.floatingCardView.transform = .identity
        }
    }

    @objc
    private func handleMoreButtonTapped() {
        if isFloatingCardVisible {
            hideFloatingCard()
        } else {
            showFloatingCard()
        }
    }
    
    private func updateFloatingCardAppearance() {
        floatingCardView.backgroundColor = resolvedCardColor().withAlphaComponent(cardOpacity)
    }

    private func resolvedCardColor() -> UIColor {
        traitCollection.userInterfaceStyle == .dark ? .black : .white
    }
    
    
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        guard previousTraitCollection?.userInterfaceStyle != traitCollection.userInterfaceStyle else { return }
        updateFloatingCardAppearance()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            if self.isFloatingCardVisible {
                self.updateFloatingCardPosition(animated: false)
            }
        })
    }
}
