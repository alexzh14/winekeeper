import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:winekeeper/models/audit_session.dart';
import 'package:winekeeper/models/wine_card.dart';
import 'package:winekeeper/models/wine_bottle.dart';
import 'package:winekeeper/screens/barcode_scanner_screen.dart';
import 'package:winekeeper/core/app_theme.dart';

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
  
  String _filterMode = 'all'; // 'all', 'discrepancies', 'missing', 'excess'

  @override
  void initState() {
    super.initState();
    cardsBox = Hive.box<WineCard>('wine_cards');
    bottlesBox = Hive.box<WineBottle>('wine_bottles');
    auditBox = Hive.box<AuditSession>('audit_sessions');
    
    // Автоматическая синхронизация при открытии экрана
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _performAutoSync();
    });
  }

  /// Автоматическая синхронизация при открытии экрана
  Future<void> _performAutoSync() async {
    if (!widget.audit.isActive) return;
    
    final changes = widget.audit.syncWithCurrentState(bottlesBox, cardsBox);
    
    if (changes['hasChanges'] == true) {
      // Сохраняем обновленную сессию
      await auditBox.put(widget.audit.id, widget.audit);
      
      // Обновляем UI
      if (mounted) {
        setState(() {});
        
        // Показываем уведомление об изменениях
        _showSyncNotification(changes);
      }
    }
  }

  /// Показать уведомление об изменениях после синхронизации
  void _showSyncNotification(Map<String, dynamic> changes) {
    final theme = Theme.of(context);
    final soldCount = (changes['soldBottles'] as Map).length;
    final removedEntriesCount = (changes['removedEntries'] as Map).length;
    
    if (soldCount == 0 && removedEntriesCount == 0) return;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: Icon(
          Icons.sync,
          color: theme.colorScheme.primary,
          size: 28,
        ),
        title: const Text(
          'Ревизия обновлена',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (soldCount > 0) ...[
              Text(
                'Проданные бутылки (${soldCount}):',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              ...(changes['soldBottles'] as Map).entries.map((entry) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    Icon(Icons.remove_circle, 
                         color: theme.colorScheme.primary, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        entry.value, // название карточки
                        style: TextStyle(color: theme.colorScheme.onSurface),
                      ),
                    ),
                  ],
                ),
              )),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Ревизия автоматически обновлена с учетом изменений',
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    return Scaffold(
      backgroundColor: const Color(0xFFF7F9FC),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _getAuditTitle(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            Text(
              widget.audit.isActive ? 'Активная ревизия' : 'Завершенная ревизия',
              style: TextStyle(
                fontSize: 12,
                color: widget.audit.isActive 
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: theme.colorScheme.onSurface,
        elevation: 0,
        // УДАЛЕНА ИКОНКА СКАНЕРА ИЗ AppBar
      ),
      body: Column(
        children: [
          _buildStatisticsHeader(),
          _buildFilterTabs(),
          Expanded(
            child: _buildDetailsList(),
          ),
        ],
      ),
      floatingActionButton: widget.audit.isActive ? _buildActiveAuditButtons() : null,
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
          // Основная статистика
          Row(
            children: [
              _buildStatCard(
                'Найдено',
                '${audit.totalFoundBottles}',
                '${audit.totalExpected}',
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
                'Время',
                audit.displayDuration,
                audit.isActive ? 'в работе' : 'завершено',
                Icons.access_time,
                theme.colorScheme.secondary,
              ),
            ],
          ),
          
          const SizedBox(height: 20),
          
          // Прогресс-бар
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Общий прогресс',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(
                    '${audit.progressPercent.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: audit.progressPercent / 100,
                backgroundColor: theme.colorScheme.outline.withOpacity(0.2),
                valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
                minHeight: 6,
              ),
            ],
          ),
          
          // Дополнительная информация
          if (audit.unknownBottlesCount > 0 || audit.lastSyncTime != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (audit.unknownBottlesCount > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Неизвестных: ${audit.unknownBottlesCount}',
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.orange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (audit.lastSyncTime != null) ...[
                  Expanded(
                    child: Text(
                      'Синхронизация: ${_formatSyncTime(audit.lastSyncTime!)}',
                      style: TextStyle(
                        fontSize: 10,
                        color: theme.colorScheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, String subtitle, IconData icon, Color color) {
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

  String _formatSyncTime(DateTime syncTime) {
    final now = DateTime.now();
    final diff = now.difference(syncTime);
    
    if (diff.inMinutes < 1) {
      return 'только что';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes} мин назад';
    } else {
      return '${syncTime.hour.toString().padLeft(2, '0')}:${syncTime.minute.toString().padLeft(2, '0')}';
    }
  }

  Widget _buildFilterTabs() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterChip('all', 'Все карточки', Icons.view_list),
            const SizedBox(width: 8),
            _buildFilterChip('discrepancies', 'Расхождения', Icons.warning_amber),
            const SizedBox(width: 8),
            _buildFilterChip('missing', 'Недостачи', Icons.remove_circle),
            const SizedBox(width: 8),
            _buildFilterChip('excess', 'Излишки', Icons.add_circle),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip(String mode, String label, IconData icon) {
    final isSelected = _filterMode == mode;
    final theme = Theme.of(context);
    
    return FilterChip(
      selected: isSelected,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 16,
            color: isSelected 
              ? Colors.white 
              : theme.colorScheme.onSurface,
          ),
          const SizedBox(width: 4),
          Text(label),
        ],
      ),
      onSelected: (selected) {
        setState(() {
          _filterMode = mode;
        });
      },
      backgroundColor: theme.colorScheme.surface,
      selectedColor: theme.colorScheme.primary,
      labelStyle: TextStyle(
        color: isSelected 
          ? Colors.white 
          : theme.colorScheme.onSurface,
        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
      ),
    );
  }

  Widget _buildDetailsList() {
    final filteredCards = _getFilteredCards();
    
    if (filteredCards.isEmpty) {
      return _buildEmptyState();
    }
    
    return ListView.builder(
      padding: const EdgeInsets.all(16).copyWith(bottom: 120), // Увеличен отступ для двух кнопок
      itemCount: filteredCards.length + 
                 (widget.audit.unknownBottlesCount > 0 && _filterMode == 'all' ? 1 : 0),
      itemBuilder: (context, index) {
        // Неизвестные бутылки в конце списка
        if (index == filteredCards.length && widget.audit.unknownBottlesCount > 0) {
          return _buildUnknownBottlesCard();
        }
        
        final cardId = filteredCards[index];
        return _buildCardDetailTile(cardId);
      },
    );
  }

  List<String> _getFilteredCards() {
    final audit = widget.audit;
    final discrepancies = audit.getDiscrepancies();
    
    switch (_filterMode) {
      case 'discrepancies':
        return discrepancies.keys.toList();
      case 'missing':
        return discrepancies.entries
          .where((e) => e.value < 0)
          .map((e) => e.key)
          .toList();
      case 'excess':
        return discrepancies.entries
          .where((e) => e.value > 0)
          .map((e) => e.key)
          .toList();
      default: // 'all'
        return audit.expectedBottles.keys.toList();
    }
  }

  Widget _buildEmptyState() {
    final theme = Theme.of(context);
    
    String message;
    switch (_filterMode) {
      case 'discrepancies':
        message = '🎉 Нет расхождений!\nВсе в порядке';
        break;
      case 'missing':
        message = '✅ Нет недостач!\nВсе бутылки на месте';
        break;
      case 'excess':
        message = '📊 Нет излишков!\nТочное соответствие';
        break;
      default:
        message = '📦 Нет данных\nдля отображения';
    }
    
    return Center(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 16,
          color: theme.colorScheme.onSurfaceVariant,
          height: 1.5,
        ),
      ),
    );
  }

  Widget _buildCardDetailTile(String cardId) {
    final audit = widget.audit;
    final card = cardsBox.get(cardId);
    final theme = Theme.of(context);
    
    if (card == null) return const SizedBox.shrink();
    
    final expected = audit.expectedBottles[cardId] ?? 0;
    final found = audit.foundBottles[cardId]?.length ?? 0;
    final difference = found - expected;
    
    Color statusColor;
    IconData statusIcon;
    String statusText;
    
    if (difference == 0) {
      statusColor = theme.colorScheme.secondary;
      statusIcon = Icons.check_circle;
      statusText = 'В порядке';
    } else if (difference < 0) {
      statusColor = Colors.red;
      statusIcon = Icons.remove_circle;
      statusText = 'Недостача ${-difference}';
    } else {
      statusColor = Colors.orange;
      statusIcon = Icons.add_circle;
      statusText = 'Излишек +${difference}';
    }
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: difference != 0 
          ? Border.all(color: statusColor, width: 1)
          : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: AppTheme.getWineColor(card.color).withOpacity(0.2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(
            child: Text(
              '${card.year}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: AppTheme.getWineColor(card.color),
              ),
            ),
          ),
        ),
        title: Text(
          card.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text('${card.country} • ${card.color} • ${card.volume}мл'),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  'Ожидалось: $expected',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'Найдено: $found',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(statusIcon, color: statusColor, size: 16),
              const SizedBox(width: 4),
              Text(
                statusText,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnknownBottlesCard() {
    final warningColor = Colors.orange;
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: warningColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.all(16),
        leading: Container(
          width: 50,
          height: 50,
          decoration: BoxDecoration(
            color: warningColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.help_outline,
            color: warningColor,
            size: 28,
          ),
        ),
        title: const Text(
          'Неизвестные бутылки',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            const Text('Штрихкоды не из вашей винотеки'),
            const SizedBox(height: 8),
            Text(
              'Найдено: ${widget.audit.unknownBottlesCount} бутылок',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: warningColor.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error, color: warningColor, size: 16),
              const SizedBox(width: 4),
              Text(
                'Проверить',
                style: TextStyle(
                  color: warningColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ОБНОВЛЕННЫЕ КНОПКИ С ПРАВИЛЬНЫМИ ЦВЕТАМИ
  Widget _buildActiveAuditButtons() {
    final theme = Theme.of(context);
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      width: double.infinity,
      child: Row(
        children: [
          // Кнопка завершения ревизии - ЗЕЛЕНАЯ ИЗ ТЕМЫ
          Expanded(
            child: FloatingActionButton.extended(
              onPressed: _completeAudit,
              backgroundColor: theme.colorScheme.tertiary, // Зеленый цвет из темы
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
      // Обновляем данные после возврата из сканера
      if (mounted) {
        // Выполняем синхронизацию при возврате
        _performAutoSync();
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
            Text('Отсканировано: ${audit.totalFoundBottles} из ${audit.totalExpected} бутылок'),
            Text('Прогресс: ${audit.progressPercent.toStringAsFixed(1)}%'),
            if (audit.unknownBottlesCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                '⚠️ Найдено ${audit.unknownBottlesCount} неизвестных бутылок',
                style: const TextStyle(color: Colors.orange),
              ),
            ],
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
            child: const Text('Завершить', style: TextStyle(color: Colors.white)),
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
        _showMessage('✅ Ревизия завершена!\nРезультаты сохранены');
      }
    }
  }

  void _showMessage(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Theme.of(context).colorScheme.primary,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }
}