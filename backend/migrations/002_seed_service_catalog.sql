-- Carga inicial del catálogo SAP de servicios aprobado para Citas Motos v2.
-- Fuente: “nivel de servicio completo.xlsx”, 140 combinaciones, sin vacíos ni triplicados.
-- Ejecutar después de backend/migrations/001_initial_schema.sql.
-- Niveles 1, 2 y 3 se insertan sin IDs explícitos; las relaciones se resuelven por texto y padre.
-- INSERT IGNORE permite repetir la carga sin duplicar rutas ya existentes.

INSERT IGNORE INTO service_level_1 (name, sort_order, is_active) VALUES
    ('Mecánica', 1, TRUE),
    ('B&P', 2, TRUE),
    ('Otros', 3, TRUE),
    ('PDI', 4, TRUE);

INSERT IGNORE INTO service_level_2 (service_level_1_id, name, sort_order, is_active)
SELECT l1.id, catalog_rows.name, catalog_rows.sort_order, TRUE
FROM (
    SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Garantía' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo Corporativo' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Seguro' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Particular' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Garantía' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Internos' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Lavado' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Seminuevos' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Accesorios' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Internos' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'PreVenta Nuevos' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Reparaciones' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'PreVenta Seminuevos' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS name, 1 AS sort_order
) AS catalog_rows
JOIN service_level_1 AS l1 ON l1.name = catalog_rows.level_1_name
ORDER BY l1.sort_order, catalog_rows.sort_order;

INSERT IGNORE INTO service_level_3 (service_level_2_id, name, sort_order, is_active)
SELECT l2.id, catalog_rows.name, catalog_rows.sort_order, TRUE
FROM (
    SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, 'Cambio Aceite' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, 'Inspección Gratuita' AS name, 2 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '500' AS name, 3 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '1 K' AS name, 4 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '2 K' AS name, 5 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '3.5 K' AS name, 6 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '4 K' AS name, 7 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '5 K' AS name, 8 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '6 K' AS name, 9 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '7 K' AS name, 10 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '8 K' AS name, 11 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '10 K' AS name, 12 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '10.5 K' AS name, 13 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '12 K' AS name, 14 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '14 K' AS name, 15 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '15 K' AS name, 16 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '16 K' AS name, 17 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '17.5 K' AS name, 18 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '18 K' AS name, 19 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '20 K' AS name, 20 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '21 K' AS name, 21 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '22 K' AS name, 22 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '24 K' AS name, 23 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '24.5 K' AS name, 24 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '25 K' AS name, 25 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '26 K' AS name, 26 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '28 K' AS name, 27 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '30 K' AS name, 28 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '31.5 K' AS name, 29 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '32 K' AS name, 30 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '34 K' AS name, 31 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '35 K' AS name, 32 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '36 K' AS name, 33 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '38 K' AS name, 34 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '38.5 K' AS name, 35 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '40 K' AS name, 36 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '42 K' AS name, 37 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '44 K' AS name, 38 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '45 K' AS name, 39 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '45.5 K' AS name, 40 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '46 K' AS name, 41 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '48 K' AS name, 42 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '49 K' AS name, 43 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '50 K' AS name, 44 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '52 K' AS name, 45 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '52.5 K' AS name, 46 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '54 K' AS name, 47 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '55 K' AS name, 48 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '56 K' AS name, 49 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '58 K' AS name, 50 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '59.5 K' AS name, 51 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '60 K' AS name, 52 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '62 K' AS name, 53 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '63 K' AS name, 54 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '64 K' AS name, 55 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '65 K' AS name, 56 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '66 K' AS name, 57 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '66.5 K' AS name, 58 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '68 K' AS name, 59 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '70 K' AS name, 60 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '72 K' AS name, 61 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '73.5 K' AS name, 62 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '74 K' AS name, 63 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '75 K' AS name, 64 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '76 K' AS name, 65 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '77 K' AS name, 66 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '78 K' AS name, 67 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '80 K' AS name, 68 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '80.5 K' AS name, 69 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '82 K' AS name, 70 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '84 K' AS name, 71 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '85 K' AS name, 72 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '86 K' AS name, 73 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '87.5 K' AS name, 74 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '88 K' AS name, 75 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '90 K' AS name, 76 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '91 K' AS name, 77 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '92 K' AS name, 78 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '94 K' AS name, 79 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '94.5 K' AS name, 80 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '95 K' AS name, 81 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '96 K' AS name, 82 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '98 K' AS name, 83 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '100 K' AS name, 84 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, '> 100 K' AS name, 85 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Diagnóstico' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Freno' AS name, 2 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Embrague' AS name, 3 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Suspensión' AS name, 4 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Dirección' AS name, 5 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Transmisión' AS name, 6 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Combustible' AS name, 7 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Refrigeración' AS name, 8 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Reparación de motor' AS name, 9 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Carga y arranque' AS name, 10 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Correctivos' AS level_2_name, 'Otros trabajos correctivos' AS name, 11 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Garantía' AS level_2_name, 'Recall' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Garantía' AS level_2_name, 'Regular' AS name, 2 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo Corporativo' AS level_2_name, 'Cambio Aceite' AS name, 1 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo Corporativo' AS level_2_name, 'Inspección Gratuita' AS name, 2 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Seguro' AS level_2_name, 'Ligero' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Seguro' AS level_2_name, 'Mediano' AS name, 2 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Seguro' AS level_2_name, 'Pesado' AS name, 3 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Seguro' AS level_2_name, 'Robo' AS name, 4 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Particular' AS level_2_name, 'Quickpaint' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Particular' AS level_2_name, 'Ligero' AS name, 2 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Particular' AS level_2_name, 'Mediano' AS name, 3 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Particular' AS level_2_name, 'Pesado' AS name, 4 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Particular' AS level_2_name, 'Robo' AS name, 5 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Garantía' AS level_2_name, 'Regular' AS name, 1 AS sort_order
    UNION ALL SELECT 'B&P' AS level_1_name, 'Internos' AS level_2_name, 'Trabajos repetidos' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Lavado' AS level_2_name, 'Lavado' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Seminuevos' AS level_2_name, 'Tasación Servicio' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Seminuevos' AS level_2_name, 'Tasación Showroom' AS name, 2 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Seminuevos' AS level_2_name, 'Acondicionamiento' AS name, 3 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Accesorios' AS level_2_name, 'Originales' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Accesorios' AS level_2_name, 'No Originales' AS name, 2 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Internos' AS level_2_name, 'Trabajos repetidos' AS name, 1 AS sort_order
    UNION ALL SELECT 'Otros' AS level_1_name, 'Internos' AS level_2_name, 'Otros Servicios' AS name, 2 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'PreVenta Nuevos' AS level_2_name, 'Exhibición' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'PreVenta Nuevos' AS level_2_name, 'Test Drive' AS name, 2 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS level_2_name, 'PDI' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS level_2_name, 'Obsequios' AS name, 2 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS level_2_name, 'KB y GPS' AS name, 3 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS level_2_name, 'Accesorios (Acc)' AS name, 4 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS level_2_name, 'Accesorios y Pintado' AS name, 5 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Venta Nuevos' AS level_2_name, 'Pintado o Wrapping' AS name, 6 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Reparaciones' AS level_2_name, 'Reparaciones' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'PreVenta Seminuevos' AS level_2_name, 'Exhibición' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'PreVenta Seminuevos' AS level_2_name, 'Test Drive' AS name, 2 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'PDI' AS name, 1 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'Obsequios' AS name, 2 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'Kit Básico (KB)' AS name, 3 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'KB y GPS' AS name, 4 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'Accesorios (Acc)' AS name, 5 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'Accesorios y Pintado' AS name, 6 AS sort_order
    UNION ALL SELECT 'PDI' AS level_1_name, 'Ventas Seminuevos' AS level_2_name, 'Pintado o Wrapping' AS name, 7 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, 'Serv.especial 1' AS name, 86 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, 'Serv.especial 2' AS name, 87 AS sort_order
    UNION ALL SELECT 'Mecánica' AS level_1_name, 'Preventivo' AS level_2_name, 'Serv.especial 3' AS name, 88 AS sort_order
) AS catalog_rows
JOIN service_level_1 AS l1 ON l1.name = catalog_rows.level_1_name
JOIN service_level_2 AS l2 ON l2.service_level_1_id = l1.id AND l2.name = catalog_rows.level_2_name
ORDER BY l1.sort_order, l2.sort_order, catalog_rows.sort_order;
