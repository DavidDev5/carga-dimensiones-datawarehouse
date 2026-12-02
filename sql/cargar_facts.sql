
-- =============================================
-- PROYECTO: DATA WAREHOUSE ITLA
-- BASE DE DATOS: DW_ITLA
-- PROCESO: CARGA DE TABLA DE HECHOS
-- =============================================

USE DW_ITLA;
GO

-- =============================================
-- 1. CREAR TABLA DE HECHOS
-- =============================================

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

        CONSTRAINT UQ_FactVentas_VentaLinea
        UNIQUE (VentaID, NumeroLinea),

        CONSTRAINT FK_FactVentas_Fecha
        FOREIGN KEY (FechaKey)
        REFERENCES DimFecha(FechaKey),

        CONSTRAINT FK_FactVentas_Cliente
        FOREIGN KEY (ClienteKey)
        REFERENCES DimCliente(ClienteKey),

        CONSTRAINT FK_FactVentas_Producto
        FOREIGN KEY (ProductoKey)
        REFERENCES DimProducto(ProductoKey),

        CONSTRAINT FK_FactVentas_Sucursal
        FOREIGN KEY (SucursalKey)
        REFERENCES DimSucursal(SucursalKey),

        CONSTRAINT FK_FactVentas_Vendedor
        FOREIGN KEY (VendedorKey)
        REFERENCES DimVendedor(VendedorKey)
    );
END;
GO

-- =============================================
-- 2. CREAR TABLA TEMPORAL DE ORIGEN (STAGING)
-- =============================================

IF OBJECT_ID('dbo.StgVentas', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.StgVentas (
        StagingVentaID INT IDENTITY(1,1) PRIMARY KEY,
        VentaID INT NULL,
        NumeroLinea INT NULL,
        Fecha DATE NULL,
        ClienteID INT NULL,
        ProductoID INT NULL,
        SucursalID INT NULL,
        VendedorID INT NULL,
        Cantidad INT NULL,
        PrecioUnitario DECIMAL(12,2) NULL,
        Descuento DECIMAL(12,2) NULL
    );
END;
GO

-- =============================================
-- 3. INSERTAR DATOS DE PRUEBA EN STAGING
-- =============================================

IF NOT EXISTS (SELECT 1 FROM dbo.StgVentas)
BEGIN
    INSERT INTO dbo.StgVentas
    (VentaID, NumeroLinea, Fecha, ClienteID,
     ProductoID, SucursalID, VendedorID,
     Cantidad, PrecioUnitario, Descuento)
    VALUES
    (1001, 1, '2024-01-10', 1, 1, 1, 1, 1, 35000, 1000),
    (1002, 1, '2024-02-15', 2, 2, 2, 2, 3, 850, 100),
    (1003, 1, '2024-03-20', 3, 3, 3, 3, 2, 1500, 0),
    (1004, 1, '2024-04-05', 99, 1, 1, 1, 1, 35000, 0),
    (1005, 1, '2024-05-10', 1, 2, 1, 2, 0, 850, 0),
    (1001, 1, '2024-01-10', 1, 1, 1, 1, 1, 35000, 1000);
END;
GO

-- =============================================
-- 4. CARGAR HECHOS VALIDANDO LAS DIMENSIONES
-- =============================================

;WITH VentasDepuradas AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY VentaID, NumeroLinea
            ORDER BY StagingVentaID
        ) AS Fila
    FROM dbo.StgVentas
)
INSERT INTO dbo.FactVentas (
    VentaID, NumeroLinea,
    FechaKey, ClienteKey, ProductoKey,
    SucursalKey, VendedorKey,
    Cantidad, PrecioUnitario,
    Descuento, TotalVenta
)
SELECT
    V.VentaID,
    V.NumeroLinea,
    F.FechaKey,
    C.ClienteKey,
    P.ProductoKey,
    S.SucursalKey,
    VD.VendedorKey,
    V.Cantidad,
    V.PrecioUnitario,
    V.Descuento,
    (V.Cantidad * V.PrecioUnitario) - V.Descuento

FROM VentasDepuradas V

INNER JOIN dbo.DimFecha F
    ON F.Fecha = V.Fecha

INNER JOIN dbo.DimCliente C
    ON C.ClienteID = V.ClienteID

INNER JOIN dbo.DimProducto P
    ON P.ProductoID = V.ProductoID

INNER JOIN dbo.DimSucursal S
    ON S.SucursalID = V.SucursalID

INNER JOIN dbo.DimVendedor VD
    ON VD.VendedorID = V.VendedorID

WHERE
    V.Fila = 1
    AND V.VentaID IS NOT NULL
    AND V.NumeroLinea IS NOT NULL
    AND V.Cantidad > 0
    AND V.PrecioUnitario >= 0
    AND V.Descuento >= 0
    AND V.Descuento <= (V.Cantidad * V.PrecioUnitario)

    AND NOT EXISTS (
        SELECT 1
        FROM dbo.FactVentas FV
        WHERE FV.VentaID = V.VentaID
          AND FV.NumeroLinea = V.NumeroLinea
    );
GO

-- =============================================
-- 5. VERIFICAR LA CARGA DE HECHOS
-- =============================================

SELECT
    FV.FactVentaKey,
    FV.VentaID,
    F.Fecha,
    C.Nombre AS Cliente,
    P.NombreProducto AS Producto,
    S.NombreSucursal AS Sucursal,
    VD.Nombre AS Vendedor,
    FV.Cantidad,
    FV.PrecioUnitario,
    FV.Descuento,
    FV.TotalVenta

FROM dbo.FactVentas FV

INNER JOIN dbo.DimFecha F
    ON FV.FechaKey = F.FechaKey

INNER JOIN dbo.DimCliente C
    ON FV.ClienteKey = C.ClienteKey

INNER JOIN dbo.DimProducto P
    ON FV.ProductoKey = P.ProductoKey

INNER JOIN dbo.DimSucursal S
    ON FV.SucursalKey = S.SucursalKey

INNER JOIN dbo.DimVendedor VD
    ON FV.VendedorKey = VD.VendedorKey;
GO

-- =============================================
-- 6. RESUMEN DE LA CARGA
-- =============================================

SELECT
    COUNT(*) AS TotalRegistros,
    SUM(TotalVenta) AS TotalVentas,
    AVG(TotalVenta) AS PromedioVentas
FROM dbo.FactVentas;
GO

-- =============================================
-- 7. VERIFICAR REGISTROS RECHAZADOS
-- =============================================

SELECT
    V.VentaID,
    V.NumeroLinea,
    V.Fecha,
    V.ClienteID,
    V.ProductoID,
    V.Cantidad,
    'Registro rechazado o duplicado' AS Motivo
FROM dbo.StgVentas V
WHERE
    V.Cantidad IS NULL
    OR V.Cantidad <= 0
    OR V.PrecioUnitario IS NULL
    OR V.PrecioUnitario < 0
    OR V.Descuento IS NULL
    OR V.Descuento < 0
    OR V.Descuento > (V.Cantidad * V.PrecioUnitario)
    OR NOT EXISTS (
        SELECT 1 FROM dbo.DimFecha F
        WHERE F.Fecha = V.Fecha
    )
    OR NOT EXISTS (
        SELECT 1 FROM dbo.DimCliente C
        WHERE C.ClienteID = V.ClienteID
    )
    OR NOT EXISTS (
        SELECT 1 FROM dbo.DimProducto P
        WHERE P.ProductoID = V.ProductoID
    )
    OR NOT EXISTS (
        SELECT 1 FROM dbo.DimSucursal S
        WHERE S.SucursalID = V.SucursalID
    )
    OR NOT EXISTS (
        SELECT 1 FROM dbo.DimVendedor VD
        WHERE VD.VendedorID = V.VendedorID
    )
    OR EXISTS (
        SELECT 1 FROM dbo.FactVentas FV
        WHERE FV.VentaID = V.VentaID
          AND FV.NumeroLinea = V.NumeroLinea
    );
GO
