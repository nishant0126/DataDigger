/*------------------------------------------------------------------------
  File        : dump_incremental.p
  Purpose     : Generate incremental schema (delta.df) between two local
                databases:
                  - DB 1 (DICTDB)  = target environment schema (to be updated)
                  - DB 2 (DICTDB2) = remote/source schema (desired state)
  Parameters  : SESSION:PARAMETER = "<output_dir>"
------------------------------------------------------------------------*/
DEFINE VARIABLE cOutDir   AS CHARACTER NO-UNDO.
DEFINE VARIABLE cFlagFile AS CHARACTER NO-UNDO.
DEFINE VARIABLE cErrFile  AS CHARACTER NO-UNDO.
DEFINE VARIABLE cDeltaDf  AS CHARACTER NO-UNDO.

cOutDir = SESSION:PARAMETER.
cFlagFile = cOutDir + "\inc_ok.flag".
cErrFile  = cOutDir + "\inc_err.txt".
cDeltaDf  = cOutDir + "\delta.df".

OS-DELETE VALUE(cFlagFile) NO-ERROR.
OS-DELETE VALUE(cErrFile)  NO-ERROR.
OS-DELETE VALUE(cDeltaDf)  NO-ERROR.

IF NUM-DBS < 2 THEN DO:
    OUTPUT TO VALUE(cErrFile).
    PUT UNFORMATTED "ERROR: Two databases must be connected to generate incremental .df." SKIP.
    OUTPUT CLOSE.
    QUIT.
END.

CREATE ALIAS DICTDB  FOR DATABASE VALUE(LDBNAME(1)).
CREATE ALIAS DICTDB2 FOR DATABASE VALUE(LDBNAME(2)).

DO ON ERROR UNDO, LEAVE:
    RUN prodict/dump_inc.p.

    FILE-INFO:FILE-NAME = cDeltaDf.
    IF FILE-INFO:FULL-PATHNAME <> ? AND FILE-INFO:FILE-SIZE > 0 THEN DO:
        OUTPUT TO VALUE(cFlagFile).
        PUT UNFORMATTED "OK" SKIP.
        OUTPUT CLOSE.
    END.
    ELSE DO:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR: dump_inc.p completed but delta.df was not created." SKIP.
        OUTPUT CLOSE.
    END.

    CATCH e AS Progress.Lang.Error:
        OUTPUT TO VALUE(cErrFile).
        PUT UNFORMATTED "ERROR during dump_inc.p: " e:GetMessage(1) SKIP.
        OUTPUT CLOSE.
    END CATCH.
END.

QUIT.
