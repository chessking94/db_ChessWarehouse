CREATE TABLE [stage].[BulkInsertMoveComplexity]
(
	GameID INT NOT NULL
	,MoveNumber INT NOT NULL
	,ColorID TINYINT NOT NULL
	,Complexity1 DECIMAL(10,9) NULL  --ChoiceComplexity
	,Complexity2 DECIMAL(10,9) NULL  --ConsequentialLossProbability
	,Complexity3 DECIMAL(10,9) NULL  --CombinedComplexity
	,CONSTRAINT PK_stgComplexities PRIMARY KEY (GameID, MoveNumber, ColorID)
)
