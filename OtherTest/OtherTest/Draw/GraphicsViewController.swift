//
//  GraphicsViewController.swift
//  OtherTest
//
//  Created by User on 2026/7/15.
//
import UIKit
import SnapKit

class GraphicsViewController: UIViewController {
    
    private let scrollView: UIScrollView = {
        let scrollView = UIScrollView()
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        return scrollView
    }()
    
    private let messageStackView: UIStackView = {
        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.spacing = 8
        return stackView
    }()
    
    private lazy var leftButton: UIButton = {
        var configuration = UIButton.Configuration.filled()
        configuration.title = "左侧发送"
        configuration.baseBackgroundColor = .systemGray4
        configuration.baseForegroundColor = .label
        
        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: #selector(sendLeftMessage), for: .touchUpInside)
        return button
    }()
    
    private lazy var rightButton: UIButton = {
        var configuration = UIButton.Configuration.filled()
        configuration.title = "右侧发送"
        configuration.baseBackgroundColor = .systemGreen
        configuration.baseForegroundColor = .white
        
        let button = UIButton(configuration: configuration)
        button.addTarget(self, action: #selector(sendRightMessage), for: .touchUpInside)
        return button
    }()
    
    private let buttonStackView: UIStackView = {
        let stackView = UIStackView()
        stackView.axis = .horizontal
        stackView.distribution = .fillEqually
        stackView.spacing = 12
        return stackView
    }()
    
    private let wordPool = [
        "今天", "这个", "消息", "气泡", "自动", "换行", "圆角", "箭头",
        "测试", "随机", "内容", "看起来", "应该", "自然", "一点", "不错",
        "继续", "发送", "左边", "右边", "灰色", "绿色", "滚动", "容器"
    ]
    
    override func viewDidLoad() {
        super.viewDidLoad()
        installUI()
        appendMessage(content: randomMessage(), side: .left)
        appendMessage(content: randomMessage(), side: .right)
        
        // 测试 revert
        // 算法建立的飞机啊；了飞机啊带来健康；是江东父老是否看见了；发撒减肥了；阿觉得浪费啊放假啦
    }
    
    private func installUI() {
        title = "消息气泡"
        view.backgroundColor = .systemBackground
        
        view.addSubview(scrollView)
        view.addSubview(buttonStackView)
        scrollView.addSubview(messageStackView)
        buttonStackView.addArrangedSubview(leftButton)
        buttonStackView.addArrangedSubview(rightButton)
        
        scrollView.snp.makeConstraints { make in
            make.top.left.right.equalTo(view.safeAreaLayoutGuide)
            make.bottom.equalTo(buttonStackView.snp.top).offset(-12)
        }
        
        messageStackView.snp.makeConstraints { make in
            make.edges.equalTo(scrollView.contentLayoutGuide).inset(16)
            make.width.equalTo(scrollView.frameLayoutGuide).offset(-32)
        }
        
        buttonStackView.snp.makeConstraints { make in
            make.left.right.equalTo(view.safeAreaLayoutGuide).inset(16)
            make.bottom.equalTo(view.safeAreaLayoutGuide).offset(-12)
            make.height.equalTo(44)
        }
    }
    
    private func appendMessage(content: String, side: MessageSide) {
        let rowView = UIView()
        let bubbleView = CustomDrawView()
        bubbleView.content = content
        
        switch side {
        case .left:
            bubbleView.arrowPosition = .left
            bubbleView.fillStyle = .gray
        case .right:
            bubbleView.arrowPosition = .right
            bubbleView.fillStyle = .green
        }
        
        rowView.addSubview(bubbleView)
        messageStackView.addArrangedSubview(rowView)
        
        bubbleView.snp.makeConstraints { make in
            make.top.bottom.equalToSuperview().inset(4)
            
            switch side {
            case .left:
                make.left.equalToSuperview()
            case .right:
                make.right.equalToSuperview()
            }
        }
        
        view.layoutIfNeeded()
        scrollToBottom()
    }
    
    private func randomMessage() -> String {
        let count = Int.random(in: 1...36)
        return (0..<count)
            .map { _ in wordPool.randomElement() ?? "消息" }
            .joined(separator: "")
    }
    
    private func scrollToBottom() {
        let bottomOffsetY = max(0, scrollView.contentSize.height - scrollView.bounds.height)
        scrollView.setContentOffset(CGPoint(x: 0, y: bottomOffsetY), animated: true)
    }
    
    @objc
    private func sendLeftMessage() {
        appendMessage(content: randomMessage(), side: .left)
    }
    
    @objc
    private func sendRightMessage() {
        appendMessage(content: randomMessage(), side: .right)
    }
}

private enum MessageSide {
    case left
    case right
}
