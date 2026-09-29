import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/parent_pin_service.dart';
import 'parent_gate_controller.dart';

/// 家长 PIN 验证页。没有 PIN 时进入设置流程（输入两次）。
class ParentGatePage extends ConsumerStatefulWidget {
  const ParentGatePage({super.key});

  @override
  ConsumerState<ParentGatePage> createState() => _ParentGatePageState();
}

class _ParentGatePageState extends ConsumerState<ParentGatePage> {
  final _padKey = GlobalKey<PinPadState>();
  bool? _hasPin;
  String? _firstEntry;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_checkPin());
  }

  Future<void> _checkPin() async {
    final has = await ref.read(parentPinServiceProvider).hasPin();
    if (mounted) setState(() => _hasPin = has);
  }

  Future<void> _onCompleted(String pin) async {
    final l10n = context.l10n;
    final gate = ref.read(parentGateProvider.notifier);
    if (_hasPin == false) {
      if (_firstEntry == null) {
        setState(() => _firstEntry = pin);
        _padKey.currentState?.clear();
        return;
      }
      if (_firstEntry != pin) {
        setState(() {
          _firstEntry = null;
          _error = l10n.pinMismatch;
        });
        _padKey.currentState?.clear();
        return;
      }
      await gate.setPinAndUnlock(pin);
      if (mounted) context.pushReplacement(AppRoutes.parent);
      return;
    }

    final ok = await gate.verify(pin);
    if (!mounted) return;
    if (ok) {
      context.pushReplacement(AppRoutes.parent);
      return;
    }
    _padKey.currentState?.clear();
    setState(() {
      _error = gate.isLockedOut
          ? l10n.pinLockedOut
          : l10n.pinWrong(gate.remainingAttempts);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final lockedOut =
        ref.watch(parentGateProvider.select((s) => s.lockedUntil)) != null &&
        ref.read(parentGateProvider.notifier).isLockedOut;
    final settingUp = _hasPin == false;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.parentTitle)),
      body: _hasPin == null
          ? const LoadingView()
          : Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      size: AppIconSizes.xl,
                      color: context.colors.primary,
                    ),
                    const SizedBox(height: AppSpacing.l),
                    Text(
                      settingUp
                          ? (_firstEntry == null
                                ? l10n.pinSetTitle
                                : l10n.pinConfirmTitle)
                          : l10n.pinEnterTitle,
                      style: context.textStyles.headlineSmall,
                    ),
                    const SizedBox(height: AppSpacing.s),
                    Text(
                      l10n.pinSubtitle,
                      style: context.textStyles.bodyLarge?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    PinPad(
                      key: _padKey,
                      enabled: !lockedOut,
                      errorText: _error,
                      backspaceLabel: l10n.commonDelete,
                      onCompleted: _onCompleted,
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
