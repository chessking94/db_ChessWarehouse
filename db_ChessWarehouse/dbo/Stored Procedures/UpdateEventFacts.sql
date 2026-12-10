CREATE PROCEDURE [dbo].[UpdateEventFacts] (
	@FileID INT = NULL
)

AS

BEGIN
	--add z-scores
	DECLARE @mid TINYINT = 1
	DECLARE @mname VARCHAR(15)
	WHILE @mid <= (SELECT MAX(MeasurementID) FROM dim.Measurements)
	BEGIN
		SELECT @mname = MeasurementName FROM dim.Measurements WHERE MeasurementID = @mid
		IF @mname IS NOT NULL AND (SELECT ScoreID FROM dim.Scores WHERE ScoreName = @mname) IS NULL  --there is a measurement name and it isn't a score
		BEGIN
			EXEC UpdateZScores @AggregationName = 'Event', @MeasurementName = @mname
			EXEC UpdateZScores @AggregationName = 'Event', @MeasurementName = @mname, @src = 'Personal', @src_stats = 'Control'
			--EXEC UpdateZScores @AggregationName = 'Game', @MeasurementName = @mname, @src = 'PersonalOnline', @src_stats = 'Control'
		END
		SET @mid = @mid + 1
	END

	DECLARE @EventsToRecalc TABLE (EventID INT NOT NULL)
	INSERT INTO @EventsToRecalc (EventID)
	SELECT DISTINCT EventID
	FROM lake.Games
	WHERE FileID = @FileID OR @FileID IS NULL

	--add z-scores for fact.EventScores
	SELECT
		es.SourceID
		,es.TimeControlID
		,es.ScoreID
		,COUNT(es.EventID) AS Ct_Score
		,AVG(es.Score) AS Avg_Score
		,STDEV(es.Score) AS SD_Score

	INTO #tmpeventscores

	FROM fact.EventScores AS es
	INNER JOIN @EventsToRecalc AS e ON es.EventID = e.EventID

	GROUP BY
		es.SourceID
		,es.TimeControlID
		,es.ScoreID


	UPDATE es

	SET es.Score_Z = (CASE WHEN t.SD_Score = 0 THEN 0 ELSE (es.Score - t.Avg_Score)/t.SD_Score END)
	
	FROM fact.EventScores AS es
	INNER JOIN #tmpeventscores AS t ON es.SourceID = t.SourceID
		AND es.TimeControlID = t.TimeControlID
		AND es.ScoreID = t.ScoreID

	WHERE es.SourceID NOT IN (1, 2)


	UPDATE es

	SET es.Score_Z = (CASE WHEN t.SD_Score = 0 THEN 0 ELSE (es.Score - t.Avg_Score)/t.SD_Score END)
	
	FROM fact.EventScores AS es
	INNER JOIN #tmpeventscores AS t ON t.SourceID = 3
		AND t.TimeControlID = 5
		AND es.ScoreID = t.ScoreID
	
	WHERE es.SourceID = 1


	DROP TABLE #tmpeventscores


	--add composite z-scores
	/*
		Methodology: Essentially a weighted average divided by the overall standard deviation
		Mathematics taken from https://stats.stackexchange.com/questions/348192/combining-z-scores-by-weighted-average-sanity-check-please
	*/
	DECLARE @T1_Weight DECIMAL(5,4)
	DECLARE @ScACPL_Weight DECIMAL(5,4)
	DECLARE @Score_Weight DECIMAL(5,4)

	SELECT
		@T1_Weight = dbo.sqlSplit(Value, '|', 1)
		,@ScACPL_Weight = dbo.sqlSplit(Value, '|', 2)
		,@Score_Weight = dbo.sqlSplit(Value, '|', 3)

	FROM dbo.Settings

	WHERE ID = 11

	IF (@T1_Weight + @ScACPL_Weight + @Score_Weight) <> 1
	BEGIN
		DECLARE @err_msg nvarchar(100) = 'Z-Score weights do not sum to 1'
		RAISERROR(@err_msg, 1, 1)
		RETURN @err_msg
	END


	UPDATE es

	SET Composite_Z = (fe.T1_Z*@T1_Weight + fe.ScACPL_Z*@ScACPL_Weight + es.Score_Z*@Score_Weight)/SQRT(POWER(@T1_Weight, 2) + POWER(@ScACPL_Weight, 2) + POWER(@Score_Weight, 2))
	
	FROM fact.EventScores AS es
	INNER JOIN @EventsToRecalc AS e ON es.EventID = e.EventID
	INNER JOIN fact.Event AS fe ON es.EventID = fe.EventID
		AND es.SourceID = fe.SourceID
		AND es.TimeControlID = fe.TimeControlID
		AND es.PlayerID = fe.PlayerID
END
