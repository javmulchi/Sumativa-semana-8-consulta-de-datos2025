-- ==================================================
-- Evaluación Semana 8: Aplicando control de acceso a BD
-- Autor: Javiera Mulchi
-- Asignatura: Consulta de bases de datos
-- Fecha: 14-12-25
-- ==================================================

-- CASO 1: Estrategia de Seguridad

-- 1. Crear usuarios
CREATE USER PRY2205_USER1 IDENTIFIED BY "Churrasco7711."
DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp QUOTA UNLIMITED ON users;

CREATE USER PRY2205_USER2 IDENTIFIED BY "Completo7711."
DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp QUOTA UNLIMITED ON users;

-- 2. Crear roles
CREATE ROLE PRY2205_ROL_D;
CREATE ROLE PRY2205_ROL_P;

-- 3. Asignar privilegios a los roles
-- ROL_D (Dueño - USER1): Permisos completos sobre sus objetos
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE SYNONYM, CREATE INDEXTYPE TO PRY2205_ROL_D;

-- ROL_P (Consultor - USER2): Necesita conectar y CREAR TABLA para el Caso 2

GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE TO PRY2205_ROL_P; 

-- 4. Asignar roles a usuarios
GRANT PRY2205_ROL_D TO PRY2205_USER1;
GRANT PRY2205_ROL_P TO PRY2205_USER2;

-- 5. Dar permisos de lectura sobre las tablas de USER1 al Rol de USER2

GRANT SELECT ON PRY2205_USER1.libros TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.ejemplares TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.prestamos TO PRY2205_ROL_P;
-- [AGREGADO]: Necesarios para los JOINS en los reportes
GRANT SELECT ON PRY2205_USER1.alumnos TO PRY2205_ROL_P;
GRANT SELECT ON PRY2205_USER1.carreras TO PRY2205_ROL_P;

-- 6. Crear Sinónimos Públicos 
CREATE PUBLIC SYNONYM libros_consulta FOR PRY2205_USER1.libros;
CREATE PUBLIC SYNONYM ejemplares_consulta FOR PRY2205_USER1.ejemplares;
CREATE PUBLIC SYNONYM prestamos_consulta FOR PRY2205_USER1.prestamos;
CREATE PUBLIC SYNONYM alumnos FOR PRY2205_USER1.alumnos; 
CREATE PUBLIC SYNONYM carreras FOR PRY2205_USER1.carreras;

-- USUARIO: PRY2205_USER1 (Dueño)
-- Caso 1 y Caso 3

-- Sinónimos privados  
CREATE SYNONYM mi_libros FOR libros;
CREATE SYNONYM mi_ejemplares FOR ejemplares;
CREATE SYNONYM mi_prestamos FOR prestamos;

-- CASO 3.1: VISTA VW_DETALLE_MULTAS 
CREATE OR REPLACE VIEW VW_DETALLE_MULTAS AS
SELECT 
    p.id_prestamo AS id_prestamo,
    a.nombre || ' ' || a.apellido AS nombre_completo_alumno,
    c.nombre AS nombre_carrera,
    l.codigo AS codigo_libro,
    l.precio AS precio_libro,
    p.fecha_devolucion AS fecha_entrega,
    p.fecha_max_devolucion AS fecha_devolucion_prevista,
    (p.fecha_devolucion - p.fecha_max_devolucion) AS dias_retraso,
    -- Multa base: 3% por día
    ROUND((p.fecha_devolucion - p.fecha_max_devolucion) * l.precio * 0.03, 0) AS multa_original,
    -- Multa final con rebajas según Tabla 4  
    CASE 
        WHEN c.id_carrera = 180 THEN ROUND((p.fecha_devolucion - p.fecha_max_devolucion) * l.precio * 0.03 * 0.94, 0) -- 6% dcto
        WHEN c.id_carrera = 320 THEN ROUND((p.fecha_devolucion - p.fecha_max_devolucion) * l.precio * 0.03 * 0.93, 0) -- 7% dcto
        WHEN c.id_carrera = 160 THEN ROUND((p.fecha_devolucion - p.fecha_max_devolucion) * l.precio * 0.03 * 0.96, 0) -- 4% dcto
        WHEN c.id_carrera = 220 THEN ROUND((p.fecha_devolucion - p.fecha_max_devolucion) * l.precio * 0.03 * 0.98, 0) -- 2% dcto
        ELSE ROUND((p.fecha_devolucion - p.fecha_max_devolucion) * l.precio * 0.03, 0) -- Sin dcto
    END AS multa_final
FROM prestamos p 
JOIN alumnos a ON p.id_alumno = a.id_alumno
JOIN carreras c ON a.id_carrera = c.id_carrera
JOIN libros l ON p.id_libro = l.id_libro
WHERE (p.fecha_devolucion - p.fecha_max_devolucion) > 0
AND EXTRACT(YEAR FROM p.fecha_devolucion) = EXTRACT(YEAR FROM ADD_MONTHS(SYSDATE,-24)) -- Hace 2 años [cite: 230]
ORDER BY p.fecha_devolucion DESC;

-- CASO 3.2: ÍNDICES 

CREATE INDEX idx_prestamos_fecha ON prestamos(fecha_devolucion);
CREATE INDEX idx_prestamos_libro ON prestamos(id_libro);
CREATE INDEX idx_prestamos_alumno ON prestamos(id_alumno);

-- USUARIO: PRY2205_USER2 (Consultor)
-- Caso 2: Reporte de Stock

-- Crear secuencia 
CREATE SEQUENCE SEQ_CONTROL_STOCK START WITH 1 INCREMENT BY 1;

-- Crear tabla usando los sinónimos públicos
CREATE TABLE CONTROL_STOCK_LIBROS AS
SELECT 
    SEQ_CONTROL_STOCK.NEXTVAL AS num_correlativo,
    l.id_libro AS id_libro,
    l.nombre AS nombre_libro,
    COUNT(e.id_ejemplar) AS total_ejemplares,
    SUM(CASE WHEN p.id_prestamo IS NOT NULL THEN 1 ELSE 0 END) AS ejemplares_prestamo,
    (COUNT(e.id_ejemplar) - SUM(CASE WHEN p.id_prestamo IS NOT NULL THEN 1 ELSE 0 END)) AS ejemplares_disponibles,
    ROUND((SUM(CASE WHEN p.id_prestamo IS NOT NULL THEN 1 ELSE 0 END)/COUNT(e.id_ejemplar))*100,0) AS porcentaje_prestamo,
    CASE WHEN (COUNT(e.id_ejemplar) - SUM(CASE WHEN p.id_prestamo IS NOT NULL THEN 1 ELSE 0 END)) > 2 THEN 'S' ELSE 'N' END AS stock_critico
FROM libros_consulta l
JOIN ejemplares_consulta e ON l.id_libro = e.id_libro
LEFT JOIN prestamos_consulta p ON e.id_ejemplar = p.id_ejemplar
AND p.id_empleado IN (190, 180, 150) -- Filtro empleados [cite: 194]
AND EXTRACT(YEAR FROM p.fecha_prestamo) = EXTRACT(YEAR FROM ADD_MONTHS(SYSDATE,-24)) -- Hace 2 años [cite: 186]
GROUP BY l.id_libro, l.nombre
ORDER BY l.id_libro;