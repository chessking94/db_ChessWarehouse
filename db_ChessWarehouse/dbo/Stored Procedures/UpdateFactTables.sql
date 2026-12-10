CREATE PROCEDURE [dbo].[UpdateFactTables] (
	@piFileID INT = NULL
)

AS

BEGIN
	EXEC dbo.InsertEventFacts @FileID = @piFileID
	EXEC dbo.UpdateEventFacts @FileID = @piFileID

	EXEC dbo.InsertGameFacts @FileID = @piFileID
	EXEC dbo.UpdateGameFacts @FileID = @piFileID

	--only update evaluation tables if completing a full recalc, no way to specify updates for just the new file
	IF @piFileID IS NULL
	BEGIN
		EXEC dbo.InsertEvaluationFacts
		EXEC dbo.InsertEvaluationSplits
		EXEC dbo.InsertEvaluationSplitsRating
		EXEC dbo.UpdateEvaluationFacts
	END
END
