import 'package:flutter/material.dart';

/// 선택은 화면 안에서만 보여 주고 저장하거나 전송하지 않는다.
class ChoiceExample extends StatefulWidget {
  const ChoiceExample({super.key});

  @override
  State<ChoiceExample> createState() => _ChoiceExampleState();
}

class _ChoiceExampleState extends State<ChoiceExample> {
  bool fair = false;
  String? choice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    void select(String value) => setState(() => choice = value);

    return Scaffold(
      appBar: AppBar(title: const Text('다크패턴 예시')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('잘못된 계층 구조', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            const Text(
              '두 화면에서 어느 버튼이 먼저 눈에 들어오나요? 실제 알림 권한을 요청하거나 선택을 저장하지 않아요.',
            ),
            const SizedBox(height: 16),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('정직한 디자인 보기'),
              value: fair,
              onChanged: (value) => setState(() {
                fair = value;
                choice = null;
              }),
            ),
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      fair ? '정직한 디자인' : '다크패턴 예시',
                      style: theme.textTheme.labelLarge,
                    ),
                    const SizedBox(height: 12),
                    Text('여행 추천 알림을 받을까요?', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: () => select('동의'),
                      child: const Text('동의'),
                    ),
                    const SizedBox(height: 8),
                    if (fair)
                      FilledButton(
                        onPressed: () => select('거절'),
                        child: const Text('거절'),
                      )
                    else
                      TextButton(
                        onPressed: () => select('거절'),
                        child: Text(
                          '거절',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    if (choice != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          '연습 선택 · $choice',
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              fair
                  ? '두 버튼의 크기와 색을 같게 맞췄어요. 어느 쪽이든 같은 노력으로 선택할 수 있어요.'
                  : '동의만 크고 선명하게 보여 줘요. 거절은 작은 글씨로 표시해 선택할 수 있다는 사실을 놓치기 쉬워요.',
            ),
          ],
        ),
      ),
    );
  }
}
