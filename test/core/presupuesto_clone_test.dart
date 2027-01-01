import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/providers/presupuesto_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbService = DatabaseService.instance;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('presupuesto_clone_');
    await dbService.cerrar();
    dbService.documentsDirectoryProvider = () async => dir;
    await dbService.database;
  });

  tearDown(() async {
    await dbService.cerrar();
    dbService.documentsDirectoryProvider = null;
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  test('mesAnteriorDe cruza año correctamente', () {
    expect(SobresRepository.mesAnteriorDe('2027-01'), '2026-12');
    expect(SobresRepository.mesAnteriorDe('2026-12'), '2026-11');
    expect(SobresRepository.mesAnteriorDe('2026-03'), '2026-02');
  });

  test('clonarDeMesAnterior sin rollover copia categoria_id, color e icono y resetea gastado', () async {
    expect(await SobresRepository.contarSobresMes('2026-12'), 0);
    expect(await SobresRepository.clonarDeMesAnterior('2027-01'), 0);

    final idAlim = await SobresRepository.crear(const Sobre(
      nombre: 'Alimentación',
      montoAsignado: 500000,
      color: '#F59E0B',
      icono: 'restaurant',
      mesReferencia: '2026-12',
      categoriaId: 2,
    ));
    await SobresRepository.registrarGastoDirecto(idAlim, 350000, 'Mercado');

    await SobresRepository.crear(const Sobre(
      nombre: 'Ahorro',
      montoAsignado: 200000,
      color: '#10B981',
      icono: 'savings',
      mesReferencia: '2026-12',
    ));

    expect(await SobresRepository.contarSobresMes('2026-12'), 2);
    expect(await SobresRepository.contarSobresMes('2027-01'), 0);

    final copiados = await SobresRepository.clonarDeMesAnterior('2027-01', conRollover: false);
    expect(copiados, 2);
    expect(await SobresRepository.contarSobresMes('2027-01'), 2);

    final enero = await SobresRepository.obtenerSobresDelMes('2027-01');
    final alimEne = enero.firstWhere((s) => s.nombre == 'Alimentación');
    expect(alimEne.montoAsignado, 500000);
    expect(alimEne.gastado, 0);
    expect(alimEne.categoriaId, 2);
    expect(alimEne.color, '#F59E0B');
    expect(alimEne.icono, 'restaurant');

    final ahorroEne = enero.firstWhere((s) => s.nombre == 'Ahorro');
    expect(ahorroEne.montoAsignado, 200000);
    expect(ahorroEne.categoriaId, isNull);
  });

  test('clonarDeMesAnterior con rollover suma solo saldos positivos (incluye gastos por categoría)', () async {
    final db = await dbService.database;

    // Sobre 1: Alimentación (500k - 300k gasto automático en dic = +200k rollover)
    await SobresRepository.crear(const Sobre(
      nombre: 'Alimentación',
      montoAsignado: 500000,
      color: '#F59E0B',
      icono: 'restaurant',
      mesReferencia: '2026-12',
      categoriaId: 2,
    ));
    await db.insert('gastos_fijos', {
      'categoria_id': 2,
      'nombre': 'Supermercado',
      'monto': 300000.0,
      'dia_pago': 10,
      'es_fijo': 0,
      'mes_referencia': '2026-12',
      'activo': 1,
    });

    // Sobre 2: Entretenimiento (100k - 180k directo = -80k -> sin rollover)
    final idEnt = await SobresRepository.crear(const Sobre(
      nombre: 'Entretenimiento',
      montoAsignado: 100000,
      color: '#EC4899',
      icono: 'celebration',
      mesReferencia: '2026-12',
      categoriaId: 5,
    ));
    await SobresRepository.registrarGastoDirecto(idEnt, 180000, 'Concierto');

    // Sobre 3: Salud (250k sin gastar = +250k rollover)
    await SobresRepository.crear(const Sobre(
      nombre: 'Salud',
      montoAsignado: 250000,
      color: '#06B6D4',
      icono: 'health_and_safety',
      mesReferencia: '2026-12',
      categoriaId: 6,
    ));

    final copiados = await SobresRepository.clonarDeMesAnterior('2027-01', conRollover: true);
    expect(copiados, 3);

    final enero = await SobresRepository.obtenerSobresDelMes('2027-01');
    expect(enero.firstWhere((s) => s.nombre == 'Alimentación').montoAsignado, 700000);
    expect(enero.firstWhere((s) => s.nombre == 'Entretenimiento').montoAsignado, 100000);
    expect(enero.firstWhere((s) => s.nombre == 'Salud').montoAsignado, 500000);
  });

  test('clonarDeMesAnterior nunca sobrescribe sobres existentes en el mes destino', () async {
    await SobresRepository.crear(const Sobre(
      nombre: 'Alimentación',
      montoAsignado: 500000,
      color: '#F59E0B',
      icono: 'restaurant',
      mesReferencia: '2026-12',
      categoriaId: 2,
    ));
    await SobresRepository.crear(const Sobre(
      nombre: 'Transporte',
      montoAsignado: 150000,
      color: '#3B82F6',
      icono: 'directions_car',
      mesReferencia: '2026-12',
      categoriaId: 3,
    ));

    // Ya existe 'alimentación ' (minúsculas y espacio) en enero con otro monto
    await SobresRepository.crear(const Sobre(
      nombre: 'alimentación ',
      montoAsignado: 800000,
      color: '#111111',
      icono: 'home',
      mesReferencia: '2027-01',
      categoriaId: 2,
    ));

    final copiados = await SobresRepository.clonarDeMesAnterior('2027-01', conRollover: true);
    expect(copiados, 1);

    final enero = await SobresRepository.obtenerSobresDelMes('2027-01');
    expect(enero, hasLength(2));
    expect(enero.firstWhere((s) => s.nombre.trim().toLowerCase() == 'alimentación').montoAsignado, 800000);
    expect(enero.firstWhere((s) => s.nombre == 'Transporte').montoAsignado, 300000);

    // Segunda ejecución es idempotente
    expect(await SobresRepository.clonarDeMesAnterior('2027-01', conRollover: true), 0);
  });
}
