-- AHL stage 4: add read-only comparison columns to the ANCO order detail grid.
-- Target: MD_01_DDSDHJQGS / MN_01_DSDHJQGS. Idempotent.
-- Must run under deployment-controlled transaction on the approved AHL database.
-- Never rename the existing chenhlechgia ("Giá + Phí + CPĐG") column.

SET NOCOUNT ON;

-- Required because AHL_ANCO_PriceAlertFormatter delegates numeric display to vnn_number.
DECLARE @AHL_NumberFormatOptions nvarchar(500) =
  N'decimalSeparator:vnn_formatnumber()[0], thousandsSeparator: vnn_formatnumber()[1], decimalPlaces: ''auto'', suffix:''''';


IF (SELECT COUNT(*) FROM dbo.ad_column
    WHERE ma_module=N'MD_01_DDSDHJQGS' AND ma_menu=N'MN_01_DSDHJQGS'
      AND ma_column=N'giadoichieu' AND hoatdong=1) <> 1
BEGIN
    RAISERROR('AHL_PRICE_GRID_TEMPLATE_MISSING_OR_DUPLICATE',16,1);
    RETURN;
END;

IF NOT EXISTS (SELECT 1 FROM dbo.ad_column WHERE ma_module=N'MD_01_DDSDHJQGS'
               AND ma_menu=N'MN_01_DSDHJQGS' AND ma_column=N'giaanco')
BEGIN
    INSERT INTO dbo.ad_column
    (ad_column_id,ad_module_id,ma_menu,ma_module,ma_column,ten_column,
     fixed,index_cot,width,key_cot,hidden,formatter,formatoptions,align,label,editable,
     important,editrules,mota,sapxep,hoatdong)
    SELECT REPLACE(CONVERT(varchar(36),NEWID()),'-',''),ad_module_id,ma_menu,ma_module,
      N'giaanco',N'Giá ANCO',fixed,N'dsdh.gianhap',N'100',N'false',N'false',
      N'AHL_ANCO_PriceAlertFormatter',@AHL_NumberFormatOptions,N'right',N'Giá ANCO',N'false',N'false',N'1',N'dsdh.gianhap',
      RIGHT(REPLICATE('0',10)+CONVERT(varchar(10),
        CONVERT(int,(SELECT MAX(sapxep) FROM dbo.ad_column
                     WHERE ma_module=N'MD_01_DDSDHJQGS'))+1),10),1
    FROM dbo.ad_column WHERE ma_module=N'MD_01_DDSDHJQGS'
       AND ma_menu=N'MN_01_DSDHJQGS' AND ma_column=N'giadoichieu' AND hoatdong=1;
END;

IF NOT EXISTS (SELECT 1 FROM dbo.ad_column WHERE ma_module=N'MD_01_DDSDHJQGS'
               AND ma_menu=N'MN_01_DSDHJQGS' AND ma_column=N'lechgiaancoahl')
BEGIN
    INSERT INTO dbo.ad_column
    (ad_column_id,ad_module_id,ma_menu,ma_module,ma_column,ten_column,
     fixed,index_cot,width,key_cot,hidden,formatter,formatoptions,align,label,editable,
     important,editrules,mota,sapxep,hoatdong)
    SELECT REPLACE(CONVERT(varchar(36),NEWID()),'-',''),ad_module_id,ma_menu,ma_module,
      N'lechgiaancoahl',N'Chênh lệch ANCO - AHL',fixed,
      N'ISNULL(dsdh.gianhap,0)-ISNULL(dsdh.giadoichieu,0)',N'135',
      N'false',N'false',N'AHL_ANCO_PriceAlertFormatter',@AHL_NumberFormatOptions,N'right',N'Chênh lệch ANCO - AHL',
      N'false',N'false',N'1',N'ISNULL(dsdh.gianhap,0)-ISNULL(dsdh.giadoichieu,0)',
      RIGHT(REPLICATE('0',10)+CONVERT(varchar(10),
        CONVERT(int,(SELECT MAX(sapxep) FROM dbo.ad_column
                     WHERE ma_module=N'MD_01_DDSDHJQGS'))+1),10),1
    FROM dbo.ad_column WHERE ma_module=N'MD_01_DDSDHJQGS'
       AND ma_menu=N'MN_01_DSDHJQGS' AND ma_column=N'giadoichieu' AND hoatdong=1;
END;

-- A previously inserted custom price column may have NULL formatoptions.
-- Keep the alert formatter, but pass identical vnn_number settings to both columns.
IF EXISTS (SELECT 1 FROM dbo.ad_column
    WHERE ma_menu=N'MN_01_DSDHJQGS' AND ma_module=N'MD_01_DDSDHJQGS'
      AND ma_column IN (N'giaanco',N'lechgiaancoahl')
      AND ISNULL(formatter,N'')<>N'AHL_ANCO_PriceAlertFormatter')
BEGIN
    RAISERROR('AHL_PRICE_ALERT_FORMATTER_UNEXPECTED',16,1);
    RETURN;
END;

UPDATE dbo.ad_column SET formatoptions=@AHL_NumberFormatOptions
WHERE ma_menu=N'MN_01_DSDHJQGS' AND ma_module=N'MD_01_DDSDHJQGS'
  AND ma_column IN (N'giaanco',N'lechgiaancoahl')
  AND formatter=N'AHL_ANCO_PriceAlertFormatter'
  AND ISNULL(formatoptions,N'')<>@AHL_NumberFormatOptions;

-- Repair legacy rows that were inserted before mota was added to this migration.
-- Preserve explicitly configured nonempty expressions.
UPDATE dbo.ad_column SET mota = N'dsdh.gianhap'
WHERE ma_menu=N'MN_01_DSDHJQGS' AND ma_module=N'MD_01_DDSDHJQGS'
  AND ma_column=N'giaanco' AND (mota IS NULL OR LTRIM(RTRIM(mota))=N'');
UPDATE dbo.ad_column SET mota = N'ISNULL(dsdh.gianhap,0)-ISNULL(dsdh.giadoichieu,0)'
WHERE ma_menu=N'MN_01_DSDHJQGS' AND ma_module=N'MD_01_DDSDHJQGS'
  AND ma_column=N'lechgiaancoahl' AND (mota IS NULL OR LTRIM(RTRIM(mota))=N'');

IF (SELECT COUNT(*) FROM dbo.ad_column
    WHERE ma_module=N'MD_01_DDSDHJQGS' AND ma_menu=N'MN_01_DSDHJQGS'
      AND ma_column IN (N'giaanco',N'lechgiaancoahl') AND hoatdong=1
      AND formatter=N'AHL_ANCO_PriceAlertFormatter'
      AND formatoptions=@AHL_NumberFormatOptions) <> 2
BEGIN
    RAISERROR('AHL_PRICE_GRID_MIGRATION_INCOMPLETE',16,1);
END;
