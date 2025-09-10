import 'dart:io';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:winekeeper/models/audit_session.dart';
import 'package:winekeeper/models/wine_card.dart';
import 'package:winekeeper/models/wine_bottle.dart';
import 'package:winekeeper/screens/barcode_scanner_screen.dart';
import 'package:winekeeper/core/app_theme.dart';
import 'package:winekeeper/services/excel_export_service.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:permission_handler/permission_handler.dart';

class AuditDetailScreen extends StatefulWidget {
  final AuditSession audit;

  const AuditDetailScreen({
    super.key,
    required this.audit,
  });

  @override
  State<AuditDetailScreen> createState() => _AuditDetailScreenState();
}

class _AuditDetailScreenState extends State<AuditDetailScreen> {
  late Box<WineCard> cardsBox;
  late Box<WineBottle> bottlesBox;
  late Box<AuditSession> auditBox;

  bool _isGeneratingReport = false; // Для лоадера на кнопке

  @override
  void initState() {
    super.initState();
    cardsBox = Hive.box<WineCard>('wine_cards');
    bottlesBox = Hive.box<WineBottle>('wine_bottles');
    auditBox = Hive.box<AuditSession>('audit_sessions');
  }

  /// Генерация Excel отчета
  Future<void> _generateReport() async {
    if (_isGeneratingReport) return;

    setState(() {
      _isGeneratingReport = true;
    });

    try {
      // Проверяем разрешения на Android
      if (Platform.isAndroid) {
        final storagePermission = await Permission.storage.status;
        if (storagePermission.isDenied) {
          final result = await Permission.storage.request();
          if (result.isDenied) {
            throw Exception('Необходимо разрешение на доступ к хранилищу');
          }
        }
      }

      // Генерируем отчет
      final filePath =
          await ExcelExportService.generateAuditReport(widget.audit);

      if (mounted) {
        _showReportActionsBottomSheet(filePath);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка создания отчета: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isGeneratingReport = false;
        });
      }
    }
  }

  /// Показывает всплывающее окно с действиями над отчетом
  void _showReportActionsBottomSheet(String filePath) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => _buildReportActionsSheet(filePath),
    );
  }

  /// Всплывающее окно с действиями
  Widget _buildReportActionsSheet(String filePath) {
    final theme = Theme.of(context);
    final fileName = filePath.split('/').last;

    return Container(
      margin: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Заголовок
          Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.green.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child:
                      Icon(Icons.check_circle, color: Colors.green, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Отчет сформирован',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Text(
                        fileName,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Navigator.pop(context);
                    File(filePath).delete().catchError((_) {});
                  },
                  icon: Icon(Icons.close),
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),

          Divider(height: 1, color: theme.colorScheme.outline.withOpacity(0.2)),

          // Кнопки действий
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                // Кнопка "Сохранить"
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _saveToDownloads(filePath),
                    icon: Icon(Icons.download_rounded, size: 20),
                    label: Text('Сохранить на устройстве'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 12),

                // Кнопка "Поделиться"
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => _shareReport(filePath),
                    icon: Icon(Icons.share_rounded, size: 20),
                    label: Text('Поделиться'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.colorScheme.primary,
                      side: BorderSide(color: theme.colorScheme.primary),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 8),

                Text(
                  'Если не выбрать действие, файл будет удален',
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurfaceVariant.withOpacity(0.7),
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Сохранение в Downloads
  Future<void> _saveToDownloads(String tempFilePath) async {
    Navigator.pop(context);

    try {
      final Directory? downloadsDir = await getDownloadsDirectory();
      if (downloadsDir == null) {
        throw Exception('Не удалось получить доступ к папке Downloads');
      }

      final fileName = tempFilePath.split('/').last;
      final newFilePath = '${downloadsDir.path}/$fileName';

      final tempFile = File(tempFilePath);
      await tempFile.copy(newFilePath);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(Icons.check_circle, color: Colors.white, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Файл сохранен',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      Text('Downloads/$fileName',
                          style: TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка сохранения: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      try {
        await File(tempFilePath).delete();
      } catch (e) {}
    }
  }

  /// Функция "Поделиться"
  Future<void> _shareReport(String tempFilePath) async {
    Navigator.pop(context);

    try {
      final XFile file = XFile(tempFilePath);
      final fileName = tempFilePath.split('/').last;

      await Share.shareXFiles(
        [file],
        text: 'Отчет по ревизии винотеки',
        subject: fileName,
      );

      Future.delayed(const Duration(seconds: 2), () async {
        try {
          await File(tempFilePath).delete();
        } catch (e) {}
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Ошибка отправки: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }

      try {
        await File(tempFilePath).delete();
      } catch (e) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final audit = widget.audit;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Text(_getAuditTitle()),
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: theme.colorScheme.onSurface,
        elevation: 0,
      ),
      body: Column(
        children: [
          _buildStatisticsHeader(),
          _buildReportButton(),
          Expanded(
            child: _buildSimpleDetailsList(),
          ),
        ],
      ),
      floatingActionButton: audit.isActive ? _buildActiveAuditButtons() : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
    );
  }

  String _getAuditTitle() {
    final date = widget.audit.startTime;
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    final year = date.year;
    final hour = date.hour.toString().padLeft(2, '0');
    final minute = date.minute.toString().padLeft(2, '0');

    return 'Ревизия $day.$month.$year в $hour:$minute';
  }

  Widget _buildStatisticsHeader() {
    final audit = widget.audit;
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Заголовок "Общий прогресс"
          Row(
            children: [
              Icon(
                Icons.analytics_outlined,
                color: theme.colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Общий прогресс',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Основная статистика
          Row(
            children: [
              _buildStatCard(
                'Найдено',
                '${audit.totalScanned}',
                'из ${audit.totalExpected}',
                Icons.inventory_2,
                theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Прогресс',
                '${audit.progressPercent.toStringAsFixed(0)}%',
                audit.isActive ? 'активна' : 'завершена',
                Icons.trending_up,
                audit.isActive
                    ? theme.colorScheme.primary
                    : theme.colorScheme.secondary,
              ),
              const SizedBox(width: 12),
              _buildStatCard(
                'Статус',
                audit.isActive ? 'Активна' : 'Готово',
                _formatDuration(audit.duration),
                Icons.access_time,
                theme.colorScheme.tertiary,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Кнопка "Сформировать отчет"
  Widget _buildReportButton() {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _isGeneratingReport ? null : _generateReport,
          style: ElevatedButton.styleFrom(
            backgroundColor: theme.colorScheme.tertiary,
            foregroundColor: theme.colorScheme.onTertiary,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            elevation: _isGeneratingReport ? 0 : 2,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_isGeneratingReport) ...[
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.onTertiary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ] else ...[
                Icon(Icons.table_chart, size: 20),
                const SizedBox(width: 8),
              ],
              Text(
                _isGeneratingReport
                    ? 'Формирование отчета...'
                    : 'Сформировать отчет',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatCard(
      String title, String value, String subtitle, IconData icon, Color color) {
    final theme = Theme.of(context);

    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            Text(
              title,
              style: TextStyle(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 8,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60);

    if (hours > 0) {
      return '${hours}ч ${minutes}м';
    } else {
      return '${minutes}м';
    }
  }

  Widget _buildSimpleDetailsList() {
    final audit = widget.audit;

    // Создаем простой список найденных бутылок
    final foundBottles = <String, String>{}; // cardId -> name

    for (final bottleId in audit.scannedBarcodes) {
      WineBottle? bottle;
      try {
        bottle = bottlesBox.values.firstWhere((b) => b.barcode == bottleId);
      } catch (e) {
        bottle = null; // Если не найдено
      }

      if (bottle != null && bottle.isActive) {
        final wineCard = cardsBox.get(bottle.cardId);
        if (wineCard != null) {
          foundBottles[bottle.cardId] =
              '${wineCard.name} (${wineCard.year ?? "без года"})';
        }
      }
    }

    if (foundBottles.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.inventory_2_outlined,
              size: 64,
              color: Colors.grey.withOpacity(0.3),
            ),
            const SizedBox(height: 16),
            Text(
              'Пока не найдено ни одной бутылки',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey.withOpacity(0.6),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    final uniqueWines = foundBottles.values.toSet().toList();

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: uniqueWines.length,
      itemBuilder: (context, index) {
        return Card(
          elevation: 2,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: ListTile(
            leading: Icon(Icons.wine_bar,
                color: Theme.of(context).colorScheme.primary),
            title: Text(uniqueWines[index]),
            subtitle: Text('Найдено при сканировании'),
          ),
        );
      },
    );
  }

  Widget _buildActiveAuditButtons() {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          // Кнопка завершения ревизии
          Expanded(
            child: FloatingActionButton.extended(
              onPressed: _completeAudit,
              backgroundColor: theme.colorScheme.tertiary,
              foregroundColor: Colors.white,
              heroTag: "complete_audit",
              label: const Text(
                'Завершить ревизию',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              icon: const Icon(Icons.check_circle_outline),
            ),
          ),
          const SizedBox(width: 12),
          // Кнопка продолжения сканирования
          Expanded(
            child: FloatingActionButton.extended(
              onPressed: _continueScanning,
              backgroundColor: theme.colorScheme.primary,
              foregroundColor: Colors.white,
              heroTag: "continue_scan",
              label: const Text(
                'Продолжить сканирование',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              icon: const Icon(Icons.qr_code_scanner),
            ),
          ),
        ],
      ),
    );
  }

  void _continueScanning() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BarcodeScannerScreen(
          mode: 'audit',
          auditSession: widget.audit,
        ),
      ),
    ).then((_) {
      if (mounted) {
        setState(() {}); // Обновляем UI после возврата из сканера
      }
    });
  }

  void _completeAudit() async {
    final audit = widget.audit;
    final theme = Theme.of(context);

    if (!audit.isActive) return;

    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Завершить ревизию?',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Отсканировано: ${audit.totalScanned} из ${audit.totalExpected} бутылок'),
            Text('Прогресс: ${audit.progressPercent.toStringAsFixed(1)}%'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Продолжить'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.secondary,
            ),
            child:
                const Text('Завершить', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (result == true) {
      // Завершаем ревизию
      audit.complete();
      await auditBox.put(audit.id, audit);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('✅ Ревизия завершена!'),
            backgroundColor: theme.colorScheme.primary,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}
