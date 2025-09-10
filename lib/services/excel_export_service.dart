import 'dart:io';
import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:winekeeper/models/audit_session.dart';
import 'package:winekeeper/models/wine_card.dart';
import 'package:winekeeper/models/wine_bottle.dart';

class ExcelExportService {
  /// Генерирует Excel отчет для ревизии
  static Future<String> generateAuditReport(AuditSession audit) async {
    try {
      // Получаем боксы с данными
      final cardsBox = Hive.box<WineCard>('wine_cards');
      final bottlesBox = Hive.box<WineBottle>('wine_bottles');

      // Создаем новый Excel документ
      final excel = Excel.createExcel();
      
      // Работаем с первым листом
      final sheetName = excel.getDefaultSheet() ?? 'Sheet1';
      final sheet = excel[sheetName];
      
      // Удаляем лишние листы если они есть
      final sheetsToDelete = excel.sheets.keys.where((name) => name != sheetName).toList();
      for (final sheetName in sheetsToDelete) {
        excel.delete(sheetName);
      }

      // Настраиваем заголовки таблицы
      _setupHeaders(sheet);

      // Заполняем данные по винам
      await _fillWineData(sheet, audit, cardsBox, bottlesBox);

      // Генерируем имя файла
      final fileName = _generateFileName(audit);

      // Получаем путь к временному файлу
      final directory = await getTemporaryDirectory();
      final filePath = '${directory.path}/$fileName';

      // Сохраняем Excel файл
      final fileBytes = excel.save();
      if (fileBytes == null) {
        throw Exception('Не удалось создать Excel файл');
      }
      
      final file = File(filePath);
      await file.writeAsBytes(fileBytes);
      
      // Проверяем что файл создался
      if (!await file.exists()) {
        throw Exception('Файл не был создан');
      }

      print('✅ Excel отчет создан: $filePath');
      return filePath;
      
    } catch (e, stackTrace) {
      print('❌ Ошибка создания Excel отчета: $e');
      print('Стек: $stackTrace');
      rethrow;
    }
  }

  /// Настройка заголовков таблицы
  static void _setupHeaders(Sheet sheet) {
    // Заголовки согласно техзаданию
    final headers = [
      'Код товара',
      'Наименование', 
      'Литры, на складе',
      'Литры, факт',
      'Штук, на складе',
      'Штуки, факт'
    ];

    // Записываем заголовки в первую строку
    for (int i = 0; i < headers.length; i++) {
      final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      
      // Применяем стиль к заголовкам (без цвета фона - упрощаем)
      cell.cellStyle = CellStyle(bold: true);
    }
  }

  /// Заполнение данных по винам
  static Future<void> _fillWineData(
    Sheet sheet,
    AuditSession audit,
    Box<WineCard> cardsBox,
    Box<WineBottle> bottlesBox,
  ) async {
    int rowIndex = 1; // Начинаем со второй строки (после заголовков)

    // Создаем карты данных из ревизии
    final expectedData = <String, int>{};
    final scannedData = <String, int>{};

    // Заполняем ожидаемые данные из expectedBottles
    for (final entry in audit.expectedBottles.entries) {
      expectedData[entry.key] = entry.value;
    }

    // Заполняем фактические данные из scannedBarcodes
    for (final barcode in audit.scannedBarcodes) {
      // Находим бутылку по штрихкоду
      WineBottle? bottle;
      try {
        bottle = bottlesBox.values.firstWhere((b) => b.barcode == barcode);
      } catch (e) {
        continue; // Пропускаем если бутылка не найдена
      }
      
      if (bottle != null && bottle.isActive) {
        final cardId = bottle.cardId;
        scannedData[cardId] = (scannedData[cardId] ?? 0) + 1;
      }
    }

    // Объединяем все карточки (и ожидаемые, и найденные)
    final allCardIds = <String>{};
    allCardIds.addAll(expectedData.keys);
    allCardIds.addAll(scannedData.keys);

    // Проходим по всем картам вин
    for (final cardId in allCardIds) {
      final expectedCount = expectedData[cardId] ?? 0;
      final actualCount = scannedData[cardId] ?? 0;

      // Получаем карточку вина
      final wineCard = cardsBox.get(cardId);
      if (wineCard == null) continue;

      // Рассчитываем литры (ожидаемые и фактические)
      final expectedLiters = (expectedCount * wineCard.volume); // уже в литрах
      final actualLiters = (actualCount * wineCard.volume);

      // Заполняем ячейки
      _setCellValue(sheet, rowIndex, 0, rowIndex); // Код товара (порядковый номер)
      _setCellValue(sheet, rowIndex, 1, wineCard.name); // Наименование
      _setCellValue(sheet, rowIndex, 2, expectedLiters.toStringAsFixed(2)); // Литры, на складе
      _setCellValue(sheet, rowIndex, 3, actualLiters.toStringAsFixed(2)); // Литры, факт
      _setCellValue(sheet, rowIndex, 4, expectedCount); // Штук, на складе
      _setCellValue(sheet, rowIndex, 5, actualCount); // Штуки, факт

      // Применяем простое цветовое кодирование (без фона - упрощаем)
      if (expectedCount != actualCount) {
        // Можно добавить стиль позже, пока просто данные
      }

      rowIndex++;
    }
  }

  /// Вспомогательный метод для установки значения ячейки
  static void _setCellValue(Sheet sheet, int row, int col, dynamic value) {
    final cell = sheet.cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
    
    if (value is String) {
      cell.value = TextCellValue(value);
    } else if (value is int) {
      cell.value = IntCellValue(value);
    } else if (value is double) {
      cell.value = DoubleCellValue(value);
    } else {
      cell.value = TextCellValue(value.toString());
    }
  }

  /// Генерация имени файла
  static String _generateFileName(AuditSession audit) {
    final now = audit.startTime;
    final dateStr = '${now.day.toString().padLeft(2, '0')}'
                   '${now.month.toString().padLeft(2, '0')}'
                   '${now.year}';
    final timeStr = '${now.hour.toString().padLeft(2, '0')}'
                   '${now.minute.toString().padLeft(2, '0')}';
    
    return 'Ревизия_${dateStr}_$timeStr.xlsx';
  }
}