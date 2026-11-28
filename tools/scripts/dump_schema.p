/*------------------------------------------------------------------------
  File        : dump_schema.p
  Purpose     : Dump full schema (.df) from the first connected database
                (defined by the environment .pf file) into a target file.
  Parameters  : SESSION:PARAMETER = "<output_df_path>|<build_dir>"
------------------------------------------------------------------------*/
DEFINE VARIABLE cParam     AS CHARACTER NO-UNDO.
DEFINE VARIABLE cDfFile    AS CHARACTER NO-UNDO.
DEFINE VARIABLE cBuildDir  AS CHARACTER NO-UNDO.
DEFINE VARIABLE cFlagFile  AS CHARACTER NO-UNDO.
DEFINE VARIABLE cErrFile   AS CHARACTER NO-UNDO.
DEFINE VARIABLE iNumDbs    AS INTEGER   NO-UNDO.

cParam = SESSION:PARAMETER.
IF NUM-ENTRIES(cParam, "|") < 2 THEN DO:
    MESSAGE "ERROR: Invalid parameter passed to dump_schema.p:" cParam.
    QUIT.
END.

cDfFile   = ENTRY(1, cParam, "|").
cBuildDir = ENTRY(2, cParam, "|").
cFlagFile = cBuildDir + "\dump_ok.flag".
cErrFile  = cBuildDir + "\dump_err.txt".

OS-DELETE VALUE(cFlagFile) NO-ERROR.
OS-DELETE VALUE(cErrFile)  NO-ERROR.

iNumDbs = NUM-DBS.
IF iNumDbs < 1 THEN DO:
    OUTPUT TO VALUE(cErrFile).
    PUT UNFORMATTED "ERROR: No database connected. Check the .pf file and network/VPN connection." SKIP.
    OUTPUT CLOSE.
    QUIT.
END.

/* Ensure DICTDB points to the primary database */
CREATE ALIAS DICTDB FOR DATABASE VALUE(LDBNAME(1)).

DO ON ERROR UNDO, LEAVE:
    RUN prodict/dump_df.p (
        INPUT "ALL",
        INPUT cDfFile,
        INPUT "ISO8859-1"
    ).

    FILE-INFO:FILE-NAME = cDfFile.
    IF FILE-INFO:FULL-PATHNAME <> ? AND FILE-INFO:FILE-SIZE > 0 THEN DO:
        OUTPUT TO VALUE(cFlagFile).
        PUT UNFORMATTED "OK" SKIP.
        OUTPUT CLOSE.
    END.
    ELSE DO:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR: dump_df.p completed but output .df file is missing or empty: " cDfFile SKIP.
        OUTPUT CLOSE.
    END.

    CATCH e AS Progress.Lang.Error:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR during dump_df.p: " e:GetMessage(1) SKIP.
        OUTPUT CLOSE.
    END CATCH.
END.

QUIT.
