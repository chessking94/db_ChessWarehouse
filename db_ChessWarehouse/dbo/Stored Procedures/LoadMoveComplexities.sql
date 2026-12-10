CREATE PROCEDURE [dbo].[LoadMoveComplexities] (
	@piFileName VARCHAR(100)  --the base name, i.e. MyFile.csv
	,@poErrorMessage NVARCHAR(MAX) = NULL OUTPUT  --description of resulting error, if one occurred
)

AS

BEGIN
	DECLARE @filetypeid SMALLINT = 4  --hard code file type; one proc, one type
	DECLARE @dir VARCHAR(200)
	DECLARE @cmd VARCHAR(500)
	DECLARE @fhid INT
	DECLARE @err_ct INT

	BEGIN TRY
		--confirm the file hasn't been processed before; assume it has if there is an entry with 0 errors in the history
		IF EXISTS (SELECT FileID FROM dbo.FileHistory WHERE FileTypeID = @filetypeid AND Filename = @piFileName AND Errors = 0)
		BEGIN
			SET @poErrorMessage = 'File previously processed'
			--;THROW 50000, @poErrorMessage, 1
			RETURN -1
		END

		--reaching here means file hasn't been processed before, continue
		SET @dir = dbo.GetSettingValue('FileProcessing Directory')
		IF RIGHT(@dir, 1) <> '\' SET @dir = @dir + '\'
		SET @dir = @dir + 'Import\' + (SELECT REPLACE(FileType, ' ', '') FROM dbo.FileTypes WHERE FileTypeID = @filetypeid) + '\'

		TRUNCATE TABLE stage.BulkInsertMoveComplexity
		SET @cmd = 'BULK INSERT stage.BulkInsertMoveComplexity FROM ''' + @dir + @piFileName + ''' WITH (FIELDTERMINATOR = '','', ROWTERMINATOR = ''\n'', FIRSTROW = 2)'
		EXECUTE (@cmd)

		--log file record
		INSERT INTO dbo.FileHistory (FileTypeID, Filename, DateStarted, Records)
		SELECT @filetypeid, @piFileName, GETDATE(), (SELECT COUNT(MoveNumber) FROM stage.BulkInsertMoveComplexity)

		SET @fhid = @@IDENTITY

		UPDATE m
		SET m.Complexity = stg.Complexity2  --ConsequentialLossProbability
		FROM lake.Moves AS m
		INNER JOIN stage.BulkInsertMoveComplexity AS stg ON m.GameID = stg.GameID
			AND m.MoveNumber = stg.MoveNumber
			AND m.ColorID = stg.ColorID

		UPDATE dbo.FileHistory
		SET DateCompleted = GETDATE()
			,Errors = ISNULL(@err_ct, 0)
			,ErrorMessage = @poErrorMessage
		WHERE FileID = @fhid

		IF @poErrorMessage IS NOT NULL
		BEGIN
			--;THROW 50000, @poErrorMessage, 1
			RETURN -1
		END

		RETURN 0
	END TRY

	BEGIN CATCH
		SET @poErrorMessage = '[' + CAST(ERROR_LINE() AS VARCHAR) + '] ' + ERROR_MESSAGE()
		IF @fhid IS NOT NULL
		BEGIN
			UPDATE dbo.FileHistory
			SET DateCompleted = GETDATE()
				,Errors = ISNULL(NULLIF(@err_ct, 0), -1)
				,ErrorMessage = @poErrorMessage
			WHERE FileID = @fhid
		END

		--;THROW 50000, @poErrorMessage, 1
		RETURN -1
	END CATCH
END
