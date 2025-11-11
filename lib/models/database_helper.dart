// lib/data/local/database_helper.dart
import 'dart:async';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_live/sqflite_live.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _db;

  DatabaseHelper._init();

  static const String _dbName = 'taller_mecanico.db';

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDB(_dbName);
    return _db!;
  }

  Future<Database> _initDB(String fileName) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, fileName);

    final db = await openDatabase(
      path,
      version: 1,
      onConfigure: (db) async {
        // HABILITA FK (IMPORTANTE PARA CLAVES FORÁNEAS)
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createDB,
      onOpen: (db) async {
        // SI YA EXISTE ARCHIVO PERO FALTAN TABLAS, LAS CREA
        await _ensureTables(db);
      },
    );

    // INICIA INSPECTOR EN LOCALHOST:8888 SOLO EN DEBUG
    if (!kReleaseMode) {
      try {
        await db.live(port: 8888);
        // ignore: avoid_print
        print('✅ SQFLITE LIVE → http://localhost:8888');
        // ignore: avoid_print
        print('💡 SI USAS CELULAR USB: adb reverse tcp:8888 tcp:8888');
      } catch (e) {
        // ignore: avoid_print
        print('⚠️ NO SE PUDO INICIAR SQFLITE LIVE: $e');
      }
    }

    return db;
  }

  // ---------------- CREACIÓN BASE (PRIMERA VEZ) ----------------
  Future<void> _createDB(Database db, int version) async {
    await _runDDL(db); // MISMAS SENTENCIAS QUE EN _ensureTables
    await _seed(db);
  }

  // --------------- GARANTIZA TABLAS EN CADA APERTURA ---------------
  Future<void> _ensureTables(Database db) async {
    await _runDDL(db); // CREATE TABLE IF NOT EXISTS ... (IDEMPOTENTE)
    await _seed(db);
  }

  // --------------- DDL CENTRALIZADO (IDEMPOTENTE) ------------------
  Future<void> _runDDL(Database db) async {
    // IMPORTANTE: TODAS USAN IF NOT EXISTS
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cargo_empleado(
        cod_cargo_emp INTEGER PRIMARY KEY AUTOINCREMENT,
        descripcion   TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS persona(
        cod_persona INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre      TEXT NOT NULL,
        apellidos   TEXT NOT NULL,
        telefono    TEXT,
        email       TEXT
      );
    ''');

    // OJO: NOMBRE CORRECTO = cod_cliente
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cliente(
        cod_cliente INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_persona INTEGER NOT NULL,
        FOREIGN KEY(cod_persona) REFERENCES persona(cod_persona)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS empleado(
        cod_empleado  INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_persona   INTEGER NOT NULL,
        cod_cargo_emp INTEGER NOT NULL,
        FOREIGN KEY(cod_persona)   REFERENCES persona(cod_persona)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_cargo_emp) REFERENCES cargo_empleado(cod_cargo_emp)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS estado_recibo(
        cod_est_rec   INTEGER PRIMARY KEY AUTOINCREMENT,
        estado_recibo TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS inventario_vehiculo(
        cod_inv_veh     INTEGER PRIMARY KEY AUTOINCREMENT,
        descripcion_inv TEXT,
        descripcion     TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS marca_vehiculo(
        cod_marca_veh INTEGER PRIMARY KEY AUTOINCREMENT,
        descripcion   TEXT NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS modelo_vehiculo(
        cod_modelo_veh     INTEGER PRIMARY KEY AUTOINCREMENT,
        anio_modelo        INTEGER,
        descripcion_modelo TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS vehiculo(
        cod_vehiculo   INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_cliente    INTEGER NOT NULL,
        cod_marca_veh  INTEGER NOT NULL,
        cod_modelo_veh INTEGER NOT NULL,
        kilometraje    INTEGER,
        placas         TEXT NOT NULL UNIQUE,
        numero_serie   TEXT,
        color          TEXT,
        FOREIGN KEY(cod_cliente)    REFERENCES cliente(cod_cliente)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_marca_veh)  REFERENCES marca_vehiculo(cod_marca_veh)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_modelo_veh) REFERENCES modelo_vehiculo(cod_modelo_veh)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS recibo_pago(
        cod_recibo_pago    INTEGER PRIMARY KEY AUTOINCREMENT,
        fecha              TEXT NOT NULL,
        total              REAL,
        a_cuenta           REAL,
        saldo              REAL,
        transferencia_pago TEXT,
        cod_cliente        INTEGER NOT NULL,
        cod_empleado       INTEGER NOT NULL,
        cod_est_rec        INTEGER NOT NULL,
        FOREIGN KEY(cod_cliente)  REFERENCES cliente(cod_cliente)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_empleado) REFERENCES empleado(cod_empleado)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_est_rec)  REFERENCES estado_recibo(cod_est_rec)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS registro_auxilio_mecanico(
        cod_reg_auxilio   INTEGER PRIMARY KEY AUTOINCREMENT,
        fecha             TEXT NOT NULL,
        ubicacion_cliente TEXT,
        cod_cliente       INTEGER NOT NULL,
        FOREIGN KEY(cod_cliente) REFERENCES cliente(cod_cliente)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS registro_servicio_taller(
        cod_ser_taller  INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_recibo_pago INTEGER NOT NULL,
        cod_vehiculo    INTEGER NOT NULL,
        cod_empleado    INTEGER NOT NULL,
        fecha_ingreso   TEXT,
        fecha_salida    TEXT,
        ingreso_en_grua INTEGER,
        observaciones   TEXT,
        FOREIGN KEY(cod_recibo_pago) REFERENCES recibo_pago(cod_recibo_pago)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_vehiculo)    REFERENCES vehiculo(cod_vehiculo)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_empleado)    REFERENCES empleado(cod_empleado)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tipo_trabajo(
        cod_tipo_trabajo INTEGER PRIMARY KEY AUTOINCREMENT,
        descripcion      TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS reg_aux_mec_tipo_trabajo(
        cod_reg_auxilio_tipo INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_reg_auxilio      INTEGER NOT NULL,
        cod_tipo_trabajo     INTEGER NOT NULL,
        detalles             TEXT,
        costo                REAL,
        FOREIGN KEY(cod_reg_auxilio)  REFERENCES registro_auxilio_mecanico(cod_reg_auxilio)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_tipo_trabajo) REFERENCES tipo_trabajo(cod_tipo_trabajo)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS reg_inventario_vehiculo(
        cod_reg_inv_veh INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_inv_veh     INTEGER NOT NULL,
        cod_vehiculo    INTEGER NOT NULL,
        cod_empleado    INTEGER NOT NULL,
        cantidad        INTEGER,
        estado          TEXT,
        FOREIGN KEY(cod_inv_veh)  REFERENCES inventario_vehiculo(cod_inv_veh)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_vehiculo) REFERENCES vehiculo(cod_vehiculo)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_empleado) REFERENCES empleado(cod_empleado)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS reg_serv_taller_tipo_trabajo(
        cod_reg_ser_taller_tipo INTEGER PRIMARY KEY AUTOINCREMENT,
        cod_ser_taller          INTEGER NOT NULL,
        cod_tipo_trabajo        INTEGER NOT NULL,
        costo                   REAL,
        detalles                TEXT,
        FOREIGN KEY(cod_ser_taller)   REFERENCES registro_servicio_taller(cod_ser_taller)
          ON UPDATE CASCADE ON DELETE CASCADE,
        FOREIGN KEY(cod_tipo_trabajo) REFERENCES tipo_trabajo(cod_tipo_trabajo)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS usuario(
        cod_usuario    INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre_usu     TEXT NOT NULL,
        contrasena_usu TEXT NOT NULL,
        correo         TEXT NOT NULL UNIQUE,
        nivel_acceso   TEXT NOT NULL,
        estado         TEXT,
        cod_empleado   INTEGER,
        FOREIGN KEY(cod_empleado) REFERENCES empleado(cod_empleado)
          ON UPDATE CASCADE ON DELETE CASCADE
      );
    ''');
  }

  // ---------------- SEED MÍNIMO ----------------
  Future<void> _seed(Database db) async {
    final r = await db.rawQuery('SELECT COUNT(*) AS c FROM estado_recibo');
    final c = (r.isNotEmpty ? (r.first['c'] as int?) : 0) ?? 0;
    if (c == 0) {
      await db.insert('estado_recibo', {'estado_recibo': 'PENDIENTE'});
      await db.insert('estado_recibo', {'estado_recibo': 'PAGADO'});
      await db.insert('estado_recibo', {'estado_recibo': 'ANULADO'});
    }
  }

  // ---------------- CRUD GENÉRICO (OPCIONAL) ----------------
  Future<int> insert(String table, Map<String, dynamic> data,
      {ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.abort}) async {
    final db = await database;
    return db.insert(table, data, conflictAlgorithm: conflictAlgorithm);
    }

  Future<List<Map<String, dynamic>>> queryAll(String table,
      {String? orderBy}) async {
    final db = await database;
    return db.query(table, orderBy: orderBy);
  }

  Future<int> updateById(
      String table, String idColumn, dynamic idValue, Map<String, dynamic> values) async {
    final db = await database;
    return db.update(table, values, where: '$idColumn = ?', whereArgs: [idValue]);
  }

  Future<int> deleteById(String table, String idColumn, dynamic idValue) async {
    final db = await database;
    return db.delete(table, where: '$idColumn = ?', whereArgs: [idValue]);
  }

  Future<List<Map<String, dynamic>>> rawQuery(String sql, [List<Object?>? args]) async {
    final db = await database;
    return db.rawQuery(sql, args);
  }

  // ---------------- RESETEO RÁPIDO (DEV) ----------------
  static Future<void> resetDevDB() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    await deleteDatabase(path);
    _db = null;
    await instance.database;
  }
}
