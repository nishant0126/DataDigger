&ANALYZE-SUSPEND _VERSION-NUMBER AB_v10r12 GUI
&ANALYZE-RESUME
&Scoped-define WINDOW-NAME CURRENT-WINDOW
&Scoped-define FRAME-NAME Dialog-Frame
&ANALYZE-SUSPEND _UIB-CODE-BLOCK _CUSTOM _DEFINITIONS Dialog-Frame 
/*------------------------------------------------------------------------

  Name : dSchemaConfig.w
  Desc : Create or edit tools\config.json for Schema Tools

  ----------------------------------------------------------------------*/
/*          This .W file was created with the Progress AppBuilder.      */
/*----------------------------------------------------------------------*/

CREATE WIDGET-POOL.
{ DataDigger.i }

DEFINE OUTPUT PARAMETER polSaved AS LOGICAL NO-UNDO INITIAL FALSE.

/* _UIB-CODE-BLOCK-END */
&ANALYZE-RESUME


&ANALYZE-SUSPEND _UIB-PREPROCESSOR-BLOCK 

&Scoped-define PROCEDURE-TYPE Dialog-Box
&Scoped-define DB-AWARE no
&Scoped-define FRAME-NAME Dialog-Frame

&Scoped-Define ENABLED-OBJECTS fiDbName fiStFileName fiStFile fiPfDir ~
fiDlcDir fiMaxIdx edEnvs btnSave btnCancel

&Scoped-Define DISPLAYED-OBJECTS fiDbName fiStFileName fiStFile fiPfDir ~
fiDlcDir fiMaxIdx edEnvs

/* _UIB-PREPROCESSOR-BLOCK-END */
&ANALYZE-RESUME


/* ***********************  Control Definitions  ********************** */

DEFINE BUTTON btnCancel AUTO-END-KEY
     LABEL "&Cancel"
     SIZE-PIXELS 80 BY 26.

DEFINE BUTTON btnSave
     LABEL "&Save config.json"
     SIZE-PIXELS 130 BY 26.

DEFINE VARIABLE fiDbName AS CHARACTER FORMAT "X(64)":U INITIAL "mydb"
     LABEL "DB Name"
     VIEW-AS FILL-IN
     SIZE-PIXELS 200 BY 21 NO-UNDO.

DEFINE VARIABLE fiStFileName AS CHARACTER FORMAT "X(128)":U INITIAL "mydb.st"
     LABEL ".st File Name"
     VIEW-AS FILL-IN
     SIZE-PIXELS 200 BY 21 NO-UNDO.

DEFINE VARIABLE fiStFile AS CHARACTER FORMAT "X(256)":U
     LABEL ".st Path (optional)"
     VIEW-AS FILL-IN
     SIZE-PIXELS 320 BY 21 NO-UNDO.

DEFINE VARIABLE fiPfDir AS CHARACTER FORMAT "X(256)":U INITIAL "../database/pf"
     LABEL ".pf Folder"
     VIEW-AS FILL-IN
     SIZE-PIXELS 320 BY 21 NO-UNDO.

DEFINE VARIABLE fiDlcDir AS CHARACTER FORMAT "X(256)":U
     LABEL "DLC Dir (optional)"
     VIEW-AS FILL-IN
     SIZE-PIXELS 320 BY 21 NO-UNDO.

DEFINE VARIABLE fiMaxIdx AS INTEGER FORMAT ">>9":U INITIAL 10
     LABEL "Max Indexes/File"
     VIEW-AS FILL-IN
     SIZE-PIXELS 60 BY 21 NO-UNDO.

DEFINE VARIABLE edEnvs AS CHARACTER
     VIEW-AS EDITOR SCROLLBAR-VERTICAL
     SIZE-PIXELS 320 BY 90
     FONT 0 NO-UNDO.


/* ************************  Frame Definitions  *********************** */

DEFINE FRAME Dialog-Frame
     fiDbName     AT Y 16  X 135 COLON-ALIGNED
     fiStFileName AT Y 44  X 135 COLON-ALIGNED
     fiStFile     AT Y 72  X 135 COLON-ALIGNED
     fiPfDir      AT Y 100 X 135 COLON-ALIGNED
     fiDlcDir     AT Y 128 X 135 COLON-ALIGNED
     fiMaxIdx     AT Y 156 X 135 COLON-ALIGNED
     "Environments (env=pfFile, one per line):" VIEW-AS TEXT
       SIZE-PIXELS 250 BY 16 AT Y 186 X 16
     edEnvs       AT Y 204 X 145 NO-LABEL
     btnSave      AT Y 310 X 245
     btnCancel    AT Y 310 X 385
     SPACE(16) SKIP(12)
    WITH VIEW-AS DIALOG-BOX KEEP-TAB-ORDER
         SIDE-LABELS NO-UNDERLINE THREE-D SCROLLABLE
         TITLE "Schema Tools Configuration (tools\config.json)"
         DEFAULT-BUTTON btnSave CANCEL-BUTTON btnCancel.


/* ***************************  Triggers  ***************************** */

ON CHOOSE OF btnSave IN FRAME Dialog-Frame
DO:
  RUN saveConfigJson.
END.


/* ***************************  Main Block  *************************** */

PAUSE 0 BEFORE-HIDE.

MAIN-BLOCK:
DO ON ERROR   UNDO MAIN-BLOCK, LEAVE MAIN-BLOCK
   ON END-KEY UNDO MAIN-BLOCK, LEAVE MAIN-BLOCK:
  RUN enable_UI.
  RUN initializeObject.
  WAIT-FOR GO OF FRAME {&FRAME-NAME}.
END.
RUN disable_UI.


/* **********************  Internal Procedures  *********************** */

PROCEDURE disable_UI :
  HIDE FRAME {&FRAME-NAME}.
END PROCEDURE.

PROCEDURE enable_UI :
  DISPLAY fiDbName fiStFileName fiStFile fiPfDir fiDlcDir fiMaxIdx edEnvs
      WITH FRAME Dialog-Frame.
  ENABLE fiDbName fiStFileName fiStFile fiPfDir fiDlcDir fiMaxIdx edEnvs btnSave btnCancel
      WITH FRAME Dialog-Frame.
  VIEW FRAME Dialog-Frame.
END PROCEDURE.

PROCEDURE initializeObject :
  DEFINE VARIABLE cEnvDlc AS CHARACTER NO-UNDO.
  DO WITH FRAME Dialog-Frame:
    FRAME Dialog-Frame:FONT = getFont("Default").
    fiStFile:SCREEN-VALUE = getProgramDir() + "database\st".
    cEnvDlc = OS-GETENV("DLC").
    IF cEnvDlc <> ? THEN fiDlcDir:SCREEN-VALUE = cEnvDlc.
    edEnvs:SCREEN-VALUE = "dev=dev.pf~nqa=qa.pf".
  END.
END PROCEDURE.

PROCEDURE saveConfigJson :
  DEFINE VARIABLE cConfigFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cDbName     AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cStFileName AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cStFile     AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cPfDir      AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cDlcDir     AS CHARACTER NO-UNDO.
  DEFINE VARIABLE iMaxIdx     AS INTEGER   NO-UNDO.
  DEFINE VARIABLE cEnvs       AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cLine       AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cEnvKey     AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cEnvVal     AS CHARACTER NO-UNDO.
  DEFINE VARIABLE iLine       AS INTEGER   NO-UNDO.
  DEFINE VARIABLE cEnvJson    AS CHARACTER NO-UNDO.

  DO WITH FRAME Dialog-Frame:
    ASSIGN
      cDbName     = TRIM(fiDbName:SCREEN-VALUE)
      cStFileName = TRIM(fiStFileName:SCREEN-VALUE)
      cStFile     = TRIM(fiStFile:SCREEN-VALUE)
      cPfDir      = TRIM(fiPfDir:SCREEN-VALUE)
      cDlcDir     = TRIM(fiDlcDir:SCREEN-VALUE)
      iMaxIdx     = INTEGER(fiMaxIdx:SCREEN-VALUE)
      cEnvs       = edEnvs:SCREEN-VALUE NO-ERROR.
  END.

  IF cDbName = "" THEN
  DO:
    MESSAGE "DB Name is required." VIEW-AS ALERT-BOX WARNING.
    RETURN NO-APPLY.
  END.

  IF cStFileName = "" THEN cStFileName = cDbName + ".st".
  IF iMaxIdx = ? OR iMaxIdx < 1 THEN iMaxIdx = 10.

  cStFile = REPLACE(cStFile, "\", "\\").
  cPfDir  = REPLACE(cPfDir,  "\", "\\").
  cDlcDir = REPLACE(cDlcDir, "\", "\\").

  cEnvJson = "".
  DO iLine = 1 TO NUM-ENTRIES(cEnvs, "~n"):
    cLine = TRIM(ENTRY(iLine, cEnvs, "~n"), " ~r").
    IF cLine = "" OR INDEX(cLine, "=") = 0 THEN NEXT.
    cEnvKey = TRIM(ENTRY(1, cLine, "=")).
    cEnvVal = TRIM(SUBSTRING(cLine, INDEX(cLine, "=") + 1)).
    IF cEnvKey <> "" AND cEnvVal <> "" THEN
      cEnvJson = cEnvJson + (IF cEnvJson = "" THEN "" ELSE ",~n")
               + SUBSTITUTE('    "&1": "&2"', cEnvKey, REPLACE(cEnvVal, "\", "\\")).
  END.

  OS-CREATE-DIR VALUE(getProgramDir() + "tools").
  cConfigFile = getProgramDir() + "tools\config.json".

  OUTPUT TO VALUE(cConfigFile).
  PUT UNFORMATTED
    "~{" SKIP
    '  "dbName": "' cDbName '",' SKIP
    '  "stFileName": "' cStFileName '",' SKIP
    '  "stFile": "' cStFile '",' SKIP
    '  "pfDir": "' cPfDir '",' SKIP
    '  "dlcDir": "' cDlcDir '",' SKIP
    '  "maxIndexesPerFile": ' iMaxIdx ',' SKIP
    '  "environments": ~{' SKIP
    cEnvJson SKIP
    '  ~}' SKIP
    "~}" SKIP.
  OUTPUT CLOSE.

  polSaved = TRUE.
  APPLY "GO" TO FRAME Dialog-Frame.
END PROCEDURE.
