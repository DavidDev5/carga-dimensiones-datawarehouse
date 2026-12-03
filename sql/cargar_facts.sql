
-- =============================================
-- PROYECTO: DATA WAREHOUSE ITLA
-- BASE DE DATOS: DW_ITLA
-- PROCESO: CARGA Y VALIDACION DE FACTVENTAS
-- =============================================

USE DW_ITLA;
GO

-- 1. CREAR TABLA DE HECHOS
IF OBJECT_ID('dbo.FactVentas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.FactVentas (
        FactVentaKey INT IDENTITY(1,1) PRIMARY KEY,
        VentaID INT NOT NULL,
        NumeroLinea INT NOT NULL,
        FechaKey INT NOT NULL,
        ClienteKey INT NOT NULL,
        ProductoKey INT NOT NULL,
        SucursalKey INT NOT NULL,
        VendedorKey INT NOT NULL,
        Cantidad INT NOT NULL,
        PrecioUnitario DECIMAL(12,2) NOT NULL,
        Descuento DECIMAL(12,2) NOT NULL,
        TotalVenta DECIMAL(14,2) NOT NULL,

        CONSTRAINT UQ_FactVentas_Venta_Linea
            UNIQUE (VentaID, NumeroLinea),

        CONSTRAINT FK_FactVentas_Fecha
            FOREIGN KEY (FechaKey) REFERENCES dbo.DimFecha(FechaKey),

        CONSTRAINT FK_FactVentas_Cliente
            FOREIGN KEY (ClienteKey) REFERENCES dbo.DimCliente(ClienteKey),

        CONSTRAINT FK_FactVentas_Producto
            FOREIGN KEY (ProductoKey) REFERENCES dbo.DimProducto(ProductoKey),

        CONSTRAINT FK_FactVentas_Sucursal
            FOREIGN KEY (SucursalKey) REFERENCES dbo.DimSucursal(SucursalKey),

        CONSTRAINT FK_FactVentas_Vendedor
            FOREIGN KEY (VendedorKey) REFERENCES dbo.DimVendedor(VendedorKey)
    );
END;
GO

-- 2. CREAR TABLA DE PREPARACION (STAGING)
IF OBJECT_ID('dbo.StgVentas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.StgVentas (
        StagingVentaID INT IDENTITY(1,1) PRIMARY KEY,
        VentaID INT,
        NumeroLinea INT,
        Fecha DATE,
        ClienteID INT,
        ProductoID INT,
        SucursalID INT,
        VendedorID INT,
        Cantidad INT,
        PrecioUnitario DECIMAL(12,2),
        Descuento DECIMAL(12,2)
    );
END;
GO

-- 3. INSERTAR DATOS DE PRUEBA SOLO SI STAGING ESTA VACIA
IF NOT EXISTS (SELECT 1 FROM dbo.StgVentas)
BEGIN
    INSERT INTO dbo.StgVentas
    (VentaID, NumeroLinea, Fecha, ClienteID, ProductoID,
     SucursalID, VendedorID, Cantidad, PrecioUnitario, Descuento)
    VALUES
    (1001, 1, '2024-01-10', 1, 1, 1, 1, 1, 35000, 1000),
    (1002, 1, '2024-02-15', 2, 2, 2, 2, 3, 850, 100),
    (1003, 1, '2024-03-20', 3, 3, 3, 3, 2, 1500, 0),
    (1004, 1, '2024-04-05', 99, 1, 1, 1, 1, 35000, 0),
    (1005, 1, '2024-05-10', 1, 2, 1, 2, 0, 850, 0),
    (1001, 1, '2024-01-10', 1, 1, 1, 1, 1, 35000, 1000);
END;
GO

-- 4. CARGAR SOLO REGISTROS VALIDOS Y NO DUPLICADOS
;WITH VentasPreparadas AS
(
    SELECT
        V.*,
        ROW_NUMBER() OVER (
            PARTITION BY V.VentaID, V.NumeroLinea
            ORDER BY V.StagingVentaID
        ) AS NumeroRegistro
    FROM dbo.StgVentas V
)
INSERT INTO dbo.FactVentas
(
    VentaID, NumeroLinea, FechaKey, ClienteKey,
    ProductoKey, SucursalKey, VendedorKey,
    Cantidad, PrecioUnitario, Descuento, TotalVenta
)
SELECT
    V.VentaID,
    V.NumeroLinea,
    F.FechaKey,
    C.ClienteKey,
    P.ProductoKey,
    S.SucursalKey,
    VE.VendedorKey,
    V.Cantidad,
    V.PrecioUnitario,
    V.Descuento,
    (V.Cantidad * V.PrecioUnitario) - V.Descuento
FROM VentasPreparadas V
INNER JOIN dbo.DimFecha F
    ON F.Fecha = V.Fecha
INNER JOIN dbo.DimCliente C
    ON C.ClienteID = V.ClienteID
INNER JOIN dbo.DimProducto P
    ON P.ProductoID = V.ProductoID
INNER JOIN dbo.DimSucursal S
    ON S.SucursalID = V.SucursalID
INNER JOIN dbo.DimVendedor VE
    ON VE.VendedorID = V.VendedorID
WHERE
    V.NumeroRegistro = 1
    AND V.VentaID IS NOT NULL
    AND V.VentaID > 0
    AND V.NumeroLinea IS NOT NULL
    AND V.NumeroLinea > 0
    AND V.Cantidad IS NOT NULL
    AND V.Cantidad > 0
    AND V.PrecioUnitario IS NOT NULL
    AND V.PrecioUnitario >= 0
    AND V.Descuento IS NOT NULL
    AND V.Descuento >= 0
    AND V.Descuento <= (V.Cantidad * V.PrecioUnitario)
    AND NOT EXISTS (
        SELECT 1
        FROM dbo.FactVentas FV
        WHERE FV.VentaID = V.VentaID
          AND FV.NumeroLinea = V.NumeroLinea
    );
GO

-- 5. CONSULTAR LOS HECHOS CARGADOS CON SUS DIMENSIONES
SELECT
    FV.FactVentaKey,
    FV.VentaID,
    FV.NumeroLinea,
    DF.Fecha,
    DC.Nombre AS NombreCliente,
    DP.NombreProducto,
    DS.NombreSucursal,
    DV.Nombre AS NombreVendedor,
    FV.Cantidad,
    FV.PrecioUnitario,
    FV.Descuento,
    FV.TotalVenta
FROM dbo.FactVentas FV
INNER JOIN dbo.DimFecha DF ON FV.FechaKey = DF.FechaKey
INNER JOIN dbo.DimCliente DC ON FV.ClienteKey = DC.ClienteKey
INNER JOIN dbo.DimProducto DP ON FV.ProductoKey = DP.ProductoKey
INNER JOIN dbo.DimSucursal DS ON FV.SucursalKey = DS.SucursalKey
INNER JOIN dbo.DimVendedor DV ON FV.VendedorKey = DV.VendedorKey;
GO

-- 6. RESUMEN DE LA CARGA
SELECT
    COUNT(*) AS TotalRegistrosCargados,
    COALESCE(SUM(TotalVenta), 0) AS MontoTotalVentas,
    COALESCE(AVG(TotalVenta), 0) AS PromedioVenta
FROM dbo.FactVentas;
GO

-- 7. IDENTIFICAR REGISTROS RECHAZADOS
;WITH Revision AS
(
    SELECT
        V.*,
        ROW_NUMBER() OVER (
            PARTITION BY V.VentaID, V.NumeroLinea
            ORDER BY V.StagingVentaID
        ) AS NumeroRegistro,
        F.FechaKey,
        C.ClienteKey,
        P.ProductoKey,
        S.SucursalKey,
        VE.VendedorKey
    FROM dbo.StgVentas V
    LEFT JOIN dbo.DimFecha F ON F.Fecha = V.Fecha
    LEFT JOIN dbo.DimCliente C ON C.ClienteID = V.ClienteID
    LEFT JOIN dbo.DimProducto P ON P.ProductoID = V.ProductoID
    LEFT JOIN dbo.DimSucursal S ON S.SucursalID = V.SucursalID
    LEFT JOIN dbo.DimVendedor VE ON VE.VendedorID = V.VendedorID
)
SELECT
    R.VentaID,
    R.NumeroLinea,
    R.Fecha,
    R.ClienteID,
    R.ProductoID,
    R.Cantidad,
    CASE
        WHEN R.NumeroRegistro > 1
            THEN 'Duplicado en staging'
        WHEN R.VentaID IS NULL OR R.VentaID <= 0
            THEN 'VentaID invalido'
        WHEN R.NumeroLinea IS NULL OR R.NumeroLinea <= 0
            THEN 'Numero de linea invalido'
        WHEN R.Cantidad IS NULL OR R.Cantidad <= 0
            THEN 'Cantidad invalida'
        WHEN R.PrecioUnitario IS NULL OR R.PrecioUnitario < 0
            THEN 'Precio unitario invalido'
        WHEN R.Descuento IS NULL OR R.Descuento < 0
             OR R.Descuento > (R.Cantidad * R.PrecioUnitario)
            THEN 'Descuento invalido'
        WHEN R.FechaKey IS NULL
            THEN 'Fecha no encontrada en DimFecha'
        WHEN R.ClienteKey IS NULL
            THEN 'Cliente no encontrado en DimCliente'
        WHEN R.ProductoKey IS NULL
            THEN 'Producto no encontrado en DimProducto'
        WHEN R.SucursalKey IS NULL
            THEN 'Sucursal no encontrada en DimSucursal'
        WHEN R.VendedorKey IS NULL
            THEN 'Vendedor no encontrado en DimVendedor'
        ELSE 'Registro no valido'
    END AS MotivoRechazo
FROM Revision R
WHERE
    R.NumeroRegistro > 1
    OR (
        R.NumeroRegistro = 1
        AND (
            R.VentaID IS NULL OR R.VentaID <= 0
            OR R.NumeroLinea IS NULL OR R.NumeroLinea <= 0
            OR R.Cantidad IS NULL OR R.Cantidad <= 0
            OR R.PrecioUnitario IS NULL OR R.PrecioUnitario < 0
            OR R.Descuento IS NULL OR R.Descuento < 0
            OR R.Descuento > (R.Cantidad * R.PrecioUnitario)
            OR R.FechaKey IS NULL
            OR R.ClienteKey IS NULL
            OR R.ProductoKey IS NULL
            OR R.SucursalKey IS NULL
            OR R.VendedorKey IS NULL
        )
    );
GO

-- 8. RESUMEN DE REGISTROS EN STAGING Y FACT
SELECT
    (SELECT COUNT(*) FROM dbo.StgVentas) AS RegistrosEnStaging,
    (SELECT COUNT(*) FROM dbo.FactVentas) AS RegistrosEnFactVentas;
GO

