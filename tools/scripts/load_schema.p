/*------------------------------------------------------------------------
  File        : load_schema.p
  Purpose     : Load schema (.df) into the connected empty local database.
  Parameters  : SESSION:PARAMETER = "<input_df_path>|<build_dir>"
------------------------------------------------------------------------*/
DEFINE VARIABLE cParam     AS CHARACTER NO-UNDO.
DEFINE VARIABLE cDfFile    AS CHARACTER NO-UNDO.
DEFINE VARIABLE cBuildDir  AS CHARACTER NO-UNDO.
DEFINE VARIABLE cFlagFile  AS CHARACTER NO-UNDO.
DEFINE VARIABLE cErrFile   AS CHARACTER NO-UNDO.
DEFINE VARIABLE cLoadErr   AS CHARACTER NO-UNDO.

cParam = SESSION:PARAMETER.
IF NUM-ENTRIES(cParam, "|") < 2 THEN DO:
    MESSAGE "ERROR: Invalid parameter passed to load_schema.p:" cParam.
    QUIT.
END.

cDfFile   = ENTRY(1, cParam, "|").
cBuildDir = ENTRY(2, cParam, "|").
cFlagFile = cBuildDir + "\load_ok.flag".
cErrFile  = cBuildDir + "\load_err.txt".

OS-DELETE VALUE(cFlagFile) NO-ERROR.
OS-DELETE VALUE(cErrFile)  NO-ERROR.

IF NUM-DBS < 1 THEN DO:
    OUTPUT TO VALUE(cErrFile).
    PUT UNFORMATTED "ERROR: Local empty database is not connected." SKIP.
    OUTPUT CLOSE.
    QUIT.
END.

CREATE ALIAS DICTDB FOR DATABASE VALUE(LDBNAME(1)).

FILE-INFO:FILE-NAME = cDfFile.
IF FILE-INFO:FULL-PATHNAME = ? THEN DO:
    OUTPUT TO VALUE(cErrFile).
    PUT UNFORMATTED "ERROR: Schema file not found: " cDfFile SKIP.
    OUTPUT CLOSE.
    QUIT.
END.

DO ON ERROR UNDO, LEAVE:
    RUN prodict/load_df.p (INPUT cDfFile).

    /* prodict/load_df.p writes <df_basename>.e in working dir if errors occur */
    cLoadErr = REPLACE(cDfFile, ".df", ".e").
    FILE-INFO:FILE-NAME = cLoadErr.
    IF FILE-INFO:FULL-PATHNAME <> ? AND FILE-INFO:FILE-SIZE > 0 THEN DO:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR: load_df.p produced error file: " cLoadErr SKIP.
        OUTPUT CLOSE.
    END.
    ELSE IF NOT CAN-FIND(FIRST _File WHERE _File._File-Number > 0) THEN DO:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR: No user tables found after load_df.p." SKIP.
        OUTPUT CLOSE.
    END.
    ELSE DO:
        OUTPUT TO VALUE(cFlagFile).
        PUT UNFORMATTED "OK" SKIP.
        OUTPUT CLOSE.
    END.

    CATCH e AS Progress.Lang.Error:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR during load_df.p: " e:GetMessage(1) SKIP.
        OUTPUT CLOSE.
    END CATCH.
END.

QUIT.
