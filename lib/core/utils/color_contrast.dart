import 'package:flutter/material.dart';

/// 返回在给定背景色上可读性最佳的对比前景色（黑或白）。
///
/// 用于动态用户色板（分类色）上的图标 / 勾选标记，
/// 保证在亮色与暗色主题下均清晰可辨，从而无需硬编码 white/black。
Color contrastColorOn(Color background) {
  // 黑/白前景对比度相等的临界点是 L ≈ 0.179，而非 0.5：
  // 令 (L+0.05)/0.05 == 1.05/(L+0.05)，解得 L = sqrt(0.0525)-0.05 ≈ 0.1791。
  // 取 0.5 会让 L∈[0.18, 0.5] 的中亮度背景配白字，对比度反而低于 4.5:1。
  return background.computeLuminance() > 0.179
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);
}
