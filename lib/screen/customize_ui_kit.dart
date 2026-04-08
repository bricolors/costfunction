import 'package:flutter/material.dart';

/// 역할/개요:
/// - 커스터마이징 관련 화면들의 공통 톤(배경/카드/버튼/헤더)을 맞추기 위한 UI 도우미입니다.
/// - 이번 리팩토링에서는 여러 화면이 각각 다른 스타일을 쓰고 있어서,
///   공통 위젯으로 묶어두면 화면 톤을 한 번에 맞추기 쉽습니다.
///
/// 신입개발자 포인트:
/// - "스타일 값"을 여러 파일에 복붙하면 나중에 수정할 때 아주 힘들어집니다.
/// - 그래서 자주 쓰는 색/모서리/버튼 모양은 한 파일에 모아두는 것이 유지보수에 유리합니다.
class CustomizeUiKit {
  static const Color pageBackground = Color(0xFF2F2F2F);
  static const Color cardBackground = Color(0xFFF2F2F2);
  static const Color headerBackground = Color(0xFFF6F6F6);
  static const Color divider = Color(0xFFD7D7D7);

  static BorderRadius get cardRadius => BorderRadius.circular(24);
  static BorderRadius get buttonRadius => BorderRadius.circular(22);

  static BoxDecoration cardDecoration({Color color = cardBackground}) {
    return BoxDecoration(
      color: color,
      borderRadius: cardRadius,
      boxShadow: const [
        BoxShadow(
          blurRadius: 10,
          offset: Offset(0, 4),
          color: Colors.black12,
        ),
      ],
    );
  }
}

/// 역할:
/// - 상단 제목/뒤로가기 헤더 카드입니다.
/// - preview color 화면과 같은 톤을 다른 화면에서도 재사용하기 위해 분리했습니다.
class CustomizeHeaderCard extends StatelessWidget {
  final String title;
  final VoidCallback? onBack;

  const CustomizeHeaderCard({super.key, required this.title, this.onBack});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
      decoration: CustomizeUiKit.cardDecoration(
        color: CustomizeUiKit.headerBackground,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: IconButton(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back, size: 40, color: Colors.black),
            ),
          ),
          Expanded(
            child: Center(
              child: Text(
                title,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(width: 56),
        ],
      ),
    );
  }
}

/// 역할:
/// - 연한 카드 배경을 통일해주는 패널 컨테이너입니다.
class CustomizePanelCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const CustomizePanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: CustomizeUiKit.cardDecoration(),
      child: child,
    );
  }
}

/// 역할:
/// - 섹션 제목 텍스트 스타일을 통일합니다.
class CustomizeSectionTitle extends StatelessWidget {
  final String text;

  const CustomizeSectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
    );
  }
}

/// 역할:
/// - 화면 설명 문구 스타일을 통일합니다.
class CustomizeSectionDescription extends StatelessWidget {
  final String text;

  const CustomizeSectionDescription(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(fontSize: 14, color: Colors.black54),
    );
  }
}

/// 역할:
/// - 공통 기본 버튼 스타일입니다.
class CustomizeFilledButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final double height;

  const CustomizeFilledButton({
    super.key,
    required this.text,
    required this.onPressed,
    this.height = 72,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: CustomizeUiKit.headerBackground,
          foregroundColor: Colors.black,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: CustomizeUiKit.buttonRadius,
          ),
        ),
        child: Text(
          text,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// 역할:
/// - 2열 액션 버튼 영역(뒤로 / 다음, 저장 완료 등)을 통일합니다.
class CustomizeBottomActionRow extends StatelessWidget {
  final String leftText;
  final VoidCallback? leftOnPressed;
  final String rightText;
  final VoidCallback? rightOnPressed;

  const CustomizeBottomActionRow({
    super.key,
    required this.leftText,
    required this.leftOnPressed,
    required this.rightText,
    required this.rightOnPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: CustomizeFilledButton(
            text: leftText,
            onPressed: leftOnPressed,
            height: 84,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: CustomizeFilledButton(
            text: rightText,
            onPressed: rightOnPressed,
            height: 84,
          ),
        ),
      ],
    );
  }
}

/// 역할:
/// - 공통 드롭다운 입력 박스 모양입니다.
class CustomizeDropdownBox<T> extends StatelessWidget {
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const CustomizeDropdownBox({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black12),
      ),
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        onChanged: onChanged,
        items: items,
      ),
    );
  }
}
