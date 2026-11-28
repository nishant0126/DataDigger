&ANALYZE-SUSPEND _VERSION-NUMBER AB_v10r12 GUI
&ANALYZE-RESUME
&Scoped-define WINDOW-NAME wSchemaTools
&ANALYZE-SUSPEND _UIB-CODE-BLOCK _CUSTOM _DEFINITIONS wSchemaTools 
/*------------------------------------------------------------------------

  Name : wSchemaTools.w
  Desc : Incremental .df Generator (Isolated Comparison DBs + Index-Batch
         Splitting) & Local Empty DB Refresh Tool

  ----------------------------------------------------------------------*/
/*          This .W file was created with the Progress AppBuilder.      */
/*----------------------------------------------------------------------*/

CREATE WIDGET-POOL.
{ DataDigger.i }

/* _UIB-CODE-BLOCK-END */
&ANALYZE-RESUME


&ANALYZE-SUSPEND _UIB-PREPROCESSOR-BLOCK 

&Scoped-define PROCEDURE-TYPE Window
&Scoped-define DB-AWARE no
&Scoped-define FRAME-NAME frSchemaTools

&Scoped-Define ENABLED-OBJECTS RECT-Inc RECT-Refresh ~
fiSrcDf btnBrowseSrcDf fiTgtFile btnBrowseTgt fiOutDir btnBrowseOut fiMaxIdx ~
btnCleanInc btnGenInc ~
fiPfFile btnBrowsePf fiDbDir btnBrowseDbDir fiStFile btnBrowseSt fiDbName ~
tbDeployOnly btnRefreshDb edLog btnConfig btnClose

&Scoped-Define DISPLAYED-OBJECTS fiSrcDf fiTgtFile fiOutDir fiMaxIdx ~
fiPfFile fiDbDir fiStFile fiDbName tbDeployOnly edLog

/* _UIB-PREPROCESSOR-BLOCK-END */
&ANALYZE-RESUME


/* ***********************  Control Definitions  ********************** */

DEFINE VAR wSchemaTools AS WIDGET-HANDLE NO-UNDO.

DEFINE RECTANGLE RECT-Inc
     EDGE-PIXELS 2 GRAPHIC-EDGE NO-FILL
     SIZE-PIXELS 650 BY 145.

DEFINE RECTANGLE RECT-Refresh
     EDGE-PIXELS 2 GRAPHIC-EDGE NO-FILL
     SIZE-PIXELS 650 BY 170.

DEFINE VARIABLE fiSrcDf AS CHARACTER FORMAT "X(256)":U
     LABEL "Desired .df (Source)"
     VIEW-AS FILL-IN
     SIZE-PIXELS 280 BY 21 NO-UNDO.

DEFINE BUTTON btnBrowseSrcDf LABEL "..." SIZE-PIXELS 24 BY 21.

DEFINE VARIABLE fiTgtFile AS CHARACTER FORMAT "X(256)":U
     LABEL "Target (.df or .pf)"
     VIEW-AS FILL-IN
     SIZE-PIXELS 280 BY 21 NO-UNDO.

DEFINE BUTTON btnBrowseTgt LABEL "..." SIZE-PIXELS 24 BY 21.

DEFINE VARIABLE fiOutDir AS CHARACTER FORMAT "X(256)":U
     LABEL "Output Folder"
     VIEW-AS FILL-IN
     SIZE-PIXELS 390 BY 21 NO-UNDO.

DEFINE BUTTON btnBrowseOut LABEL "..." SIZE-PIXELS 24 BY 21.

DEFINE VARIABLE fiMaxIdx AS INTEGER FORMAT ">>9":U INITIAL 10
     LABEL "Max Indexes/File"
     VIEW-AS FILL-IN
     SIZE-PIXELS 50 BY 21 NO-UNDO.

DEFINE BUTTON btnCleanInc
     LABEL "&Clean Comparison DBs"
     SIZE-PIXELS 160 BY 26.

DEFINE BUTTON btnGenInc
     LABEL "&Generate Incremental .df"
     SIZE-PIXELS 170 BY 26.

DEFINE VARIABLE fiPfFile AS CHARACTER FORMAT "X(256)":U
     LABEL "Source .pf File"
     VIEW-AS FILL-IN
     SIZE-PIXELS 390 BY 21 NO-UNDO.

DEFINE BUTTON btnBrowsePf LABEL "..." SIZE-PIXELS 24 BY 21.

DEFINE VARIABLE fiDbDir AS CHARACTER FORMAT "X(256)":U
     LABEL "Local DB Folder"
     VIEW-AS FILL-IN
     SIZE-PIXELS 390 BY 21 NO-UNDO.

DEFINE BUTTON btnBrowseDbDir LABEL "..." SIZE-PIXELS 24 BY 21.

DEFINE VARIABLE fiStFile AS CHARACTER FORMAT "X(256)":U
     LABEL "Structure (.st)"
     VIEW-AS FILL-IN
     SIZE-PIXELS 390 BY 21 NO-UNDO.

DEFINE BUTTON btnBrowseSt LABEL "..." SIZE-PIXELS 24 BY 21.

DEFINE VARIABLE fiDbName AS CHARACTER FORMAT "X(64)":U
     LABEL "DB Name"
     VIEW-AS FILL-IN
     SIZE-PIXELS 160 BY 21 NO-UNDO.

DEFINE VARIABLE tbDeployOnly AS LOGICAL INITIAL NO
     LABEL "Deploy-Only (existing staging)"
     VIEW-AS TOGGLE-BOX
     SIZE-PIXELS 200 BY 21 NO-UNDO.

DEFINE BUTTON btnRefreshDb
     LABEL "&Refresh Local Empty DB"
     SIZE-PIXELS 170 BY 26.

DEFINE VARIABLE edLog AS CHARACTER
     VIEW-AS EDITOR SCROLLBAR-VERTICAL
     SIZE-PIXELS 650 BY 140
     FONT 0 NO-UNDO.

DEFINE BUTTON btnConfig
     LABEL "Con&fig..."
     SIZE-PIXELS 90 BY 26.

DEFINE BUTTON btnClose AUTO-END-KEY
     LABEL "&Close"
     SIZE-PIXELS 80 BY 26.


/* ************************  Frame Definitions  *********************** */

DEFINE FRAME frSchemaTools
     "Incremental .df Generator (Isolated Comparison DBs + Index-Batch Split)" VIEW-AS TEXT
       SIZE-PIXELS 440 BY 16 AT Y 6 X 20
     RECT-Inc       AT Y 16 X 12
     fiSrcDf        AT Y 34 X 130 COLON-ALIGNED
     btnBrowseSrcDf AT Y 34 X 422
     fiMaxIdx       AT Y 34 X 555 COLON-ALIGNED
     fiTgtFile      AT Y 62 X 130 COLON-ALIGNED
     btnBrowseTgt   AT Y 62 X 422
     fiOutDir       AT Y 90 X 130 COLON-ALIGNED
     btnBrowseOut   AT Y 90 X 532
     btnCleanInc    AT Y 122 X 310
     btnGenInc      AT Y 122 X 478

     "Refresh Local Empty DB (via tools\Refresh-LocalDb.ps1)" VIEW-AS TEXT
       SIZE-PIXELS 360 BY 16 AT Y 170 X 20
     RECT-Refresh  AT Y 180 X 12
     fiPfFile      AT Y 198 X 130 COLON-ALIGNED
     btnBrowsePf   AT Y 198 X 532
     fiDbDir       AT Y 226 X 130 COLON-ALIGNED
     btnBrowseDbDir AT Y 226 X 532
     fiStFile      AT Y 254 X 130 COLON-ALIGNED
     btnBrowseSt   AT Y 254 X 532
     fiDbName      AT Y 282 X 130 COLON-ALIGNED
     tbDeployOnly  AT Y 282 X 315
     btnRefreshDb  AT Y 312 X 478

     edLog         AT Y 362 X 12 NO-LABEL
     btnConfig     AT Y 510 X 12
     btnClose      AT Y 510 X 582
    WITH 1 DOWN NO-BOX KEEP-TAB-ORDER OVERLAY
         SIDE-LABELS NO-UNDERLINE THREE-D
         AT X 0 Y 0
         SIZE-PIXELS 676 BY 548.


/* *************************  Create Window  ************************** */

IF SESSION:DISPLAY-TYPE = "GUI":U THEN
  CREATE WINDOW wSchemaTools ASSIGN
         HIDDEN             = YES
         TITLE              = "DataDigger - Schema Tools"
         HEIGHT-P           = 548
         WIDTH-P            = 676
         MAX-HEIGHT-P       = 548
         MAX-WIDTH-P        = 676
         MIN-HEIGHT-P       = 548
         MIN-WIDTH-P        = 676
         RESIZE             = NO
         SCROLL-BARS        = NO
         STATUS-AREA        = NO
         THREE-D            = YES
         MESSAGE-AREA       = NO
         SENSITIVE          = YES.
ELSE {&WINDOW-NAME} = CURRENT-WINDOW.


/* ***************************  Triggers  ***************************** */

ON WINDOW-CLOSE OF wSchemaTools
DO:
  APPLY "CLOSE":U TO THIS-PROCEDURE.
  RETURN NO-APPLY.
END.

ON CHOOSE OF btnClose IN FRAME frSchemaTools
DO:
  APPLY "CLOSE":U TO THIS-PROCEDURE.
END.

ON CHOOSE OF btnConfig IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE lSaved AS LOGICAL NO-UNDO.
  RUN VALUE(getProgramDir() + "dSchemaConfig.w") (OUTPUT lSaved).
  IF lSaved THEN RUN appendLog("Saved configuration: " + getProgramDir() + "tools\config.json").
END.

ON CHOOSE OF btnBrowseSrcDf IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE cFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE lOk   AS LOGICAL   NO-UNDO.
  SYSTEM-DIALOG GET-FILE cFile FILTERS "Definition Files (*.df)" "*.df" INITIAL-DIR (getProgramDir() + "database\df") MUST-EXIST USE-FILENAME UPDATE lOk.
  IF lOk THEN fiSrcDf:SCREEN-VALUE = cFile.
END.

ON CHOOSE OF btnBrowseTgt IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE cFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE lOk   AS LOGICAL   NO-UNDO.
  SYSTEM-DIALOG GET-FILE cFile FILTERS "Schema/Param Files (*.df;*.pf)" "*.df;*.pf" INITIAL-DIR (getProgramDir() + "database\df") MUST-EXIST USE-FILENAME UPDATE lOk.
  IF lOk THEN fiTgtFile:SCREEN-VALUE = cFile.
END.

ON CHOOSE OF btnBrowseOut IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE cDir AS CHARACTER NO-UNDO.
  SYSTEM-DIALOG GET-DIR cDir INITIAL-DIR fiOutDir:SCREEN-VALUE TITLE "Select Output Folder".
  IF cDir <> "" THEN fiOutDir:SCREEN-VALUE = cDir.
END.

ON CHOOSE OF btnBrowsePf IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE cFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE lOk   AS LOGICAL   NO-UNDO.
  SYSTEM-DIALOG GET-FILE cFile FILTERS "Parameter Files (*.pf)" "*.pf" INITIAL-DIR (getProgramDir() + "database\pf") MUST-EXIST USE-FILENAME UPDATE lOk.
  IF lOk THEN fiPfFile:SCREEN-VALUE = cFile.
END.

ON CHOOSE OF btnBrowseDbDir IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE cDir AS CHARACTER NO-UNDO.
  SYSTEM-DIALOG GET-DIR cDir INITIAL-DIR fiDbDir:SCREEN-VALUE TITLE "Select Target Local DB Folder".
  IF cDir <> "" THEN fiDbDir:SCREEN-VALUE = cDir.
END.

ON CHOOSE OF btnBrowseSt IN FRAME frSchemaTools
DO:
  DEFINE VARIABLE cFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE lOk   AS LOGICAL   NO-UNDO.
  SYSTEM-DIALOG GET-FILE cFile FILTERS "Structure Files (*.st)" "*.st" INITIAL-DIR (getProgramDir() + "database\st") MUST-EXIST USE-FILENAME UPDATE lOk.
  IF lOk THEN fiStFile:SCREEN-VALUE = cFile.
END.

ON CHOOSE OF btnCleanInc IN FRAME frSchemaTools
DO:
  RUN cleanComparisonDbs.
END.

ON CHOOSE OF btnGenInc IN FRAME frSchemaTools
DO:
  RUN generateIncrementalDf.
END.

ON CHOOSE OF btnRefreshDb IN FRAME frSchemaTools
DO:
  RUN refreshLocalDb.
END.


/* ***************************  Main Block  *************************** */

ASSIGN CURRENT-WINDOW                = {&WINDOW-NAME}
       THIS-PROCEDURE:CURRENT-WINDOW = {&WINDOW-NAME}.

ON CLOSE OF THIS-PROCEDURE
DO:
  RUN saveSettings.
  RUN disable_UI.
END.

PAUSE 0 BEFORE-HIDE.

MAIN-BLOCK:
DO ON ERROR   UNDO MAIN-BLOCK, LEAVE MAIN-BLOCK
   ON END-KEY UNDO MAIN-BLOCK, LEAVE MAIN-BLOCK:
  RUN enable_UI.
  RUN initializeObject.
  IF NOT THIS-PROCEDURE:PERSISTENT THEN
    WAIT-FOR CLOSE OF THIS-PROCEDURE.
END.


/* **********************  Internal Procedures  *********************** */

PROCEDURE appendLog :
  DEFINE INPUT PARAMETER pcLine AS CHARACTER NO-UNDO.
  DO WITH FRAME frSchemaTools:
    edLog:SCREEN-VALUE = (IF edLog:SCREEN-VALUE = "" THEN pcLine ELSE edLog:SCREEN-VALUE + "~n" + pcLine).
  END.
END PROCEDURE.

PROCEDURE cleanComparisonDbs :
  DEFINE VARIABLE cDbDir   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cLogFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cCmd     AS CHARACTER NO-UNDO.

  DO WITH FRAME frSchemaTools:
    cDbDir = RIGHT-TRIM(TRIM(fiDbDir:SCREEN-VALUE), "/\").
  END.
  IF cDbDir = "" THEN RETURN.

  cLogFile = SESSION:TEMP-DIRECTORY + "dd_clean_inc.log".
  OS-DELETE VALUE(cLogFile) NO-ERROR.

  cCmd = 'powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -Path '''
       + cDbDir + ''' -Directory -Filter ''_inc_build_*'' | ForEach-Object ~{ Remove-Item $_.FullName -Recurse -Force; Write-Output (''Deleted: '' + $_.FullName) ~} > '''
       + cLogFile + ''' 2>&1"'.

  SESSION:SET-WAIT-STATE("general").
  OS-COMMAND SILENT VALUE(cCmd).
  SESSION:SET-WAIT-STATE("").

  IF SEARCH(cLogFile) <> ? THEN
  DO:
    DEFINE VARIABLE cOutput AS LONGCHAR NO-UNDO.
    COPY-LOB FILE cLogFile TO cOutput NO-ERROR.
    IF LENGTH(cOutput) > 0 THEN
      RUN appendLog(STRING(SUBSTRING(cOutput, 1, 15000))).
    ELSE
      RUN appendLog("No _inc_build_* folders found in " + cDbDir).
  END.
END PROCEDURE.

PROCEDURE disable_UI :
  IF SESSION:DISPLAY-TYPE = "GUI":U AND VALID-HANDLE(wSchemaTools)
  THEN DELETE WIDGET wSchemaTools.
END PROCEDURE.

PROCEDURE enable_UI :
  DISPLAY fiSrcDf fiTgtFile fiOutDir fiMaxIdx
          fiPfFile fiDbDir fiStFile fiDbName tbDeployOnly edLog
      WITH FRAME frSchemaTools IN WINDOW wSchemaTools.
  ENABLE RECT-Inc RECT-Refresh
         fiSrcDf btnBrowseSrcDf fiTgtFile btnBrowseTgt fiOutDir btnBrowseOut fiMaxIdx
         btnCleanInc btnGenInc
         fiPfFile btnBrowsePf fiDbDir btnBrowseDbDir fiStFile btnBrowseSt fiDbName
         tbDeployOnly btnRefreshDb edLog btnConfig btnClose
      WITH FRAME frSchemaTools IN WINDOW wSchemaTools.
  VIEW {&WINDOW-NAME}.
END PROCEDURE.

PROCEDURE generateIncrementalDf :
  DEFINE VARIABLE cSrcDf   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cTgtFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cOutDir  AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cDbDir   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cDbName  AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cStFile  AS CHARACTER NO-UNDO.
  DEFINE VARIABLE iMaxIdx  AS INTEGER   NO-UNDO.
  DEFINE VARIABLE cScript  AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cLogFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cCmd     AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cTgtArg  AS CHARACTER NO-UNDO.

  DO WITH FRAME frSchemaTools:
    ASSIGN
      cSrcDf   = TRIM(fiSrcDf:SCREEN-VALUE)
      cTgtFile = TRIM(fiTgtFile:SCREEN-VALUE)
      cOutDir  = RIGHT-TRIM(TRIM(fiOutDir:SCREEN-VALUE), "/\")
      cDbDir   = RIGHT-TRIM(TRIM(fiDbDir:SCREEN-VALUE), "/\")
      cDbName  = TRIM(fiDbName:SCREEN-VALUE)
      cStFile  = TRIM(fiStFile:SCREEN-VALUE)
      iMaxIdx  = INTEGER(fiMaxIdx:SCREEN-VALUE) NO-ERROR.
  END.

  IF iMaxIdx = ? OR iMaxIdx < 1 THEN iMaxIdx = 10.
  IF cOutDir = "" THEN cOutDir = getProgramDir() + "database\df\incremental_out".

  cScript = getProgramDir() + "tools\Generate-IncrementalDf.ps1".
  IF SEARCH(cScript) = ? THEN
  DO:
    RUN appendLog("ERROR: Script not found: " + cScript).
    RETURN.
  END.

  IF cSrcDf = "" OR cTgtFile = "" OR cDbDir = "" OR cDbName = "" THEN
  DO:
    RUN appendLog("ERROR: Provide Desired .df, Target (.df or .pf), Local DB Folder, and DB Name.").
    RETURN.
  END.

  IF cTgtFile MATCHES "*.df" THEN
    cTgtArg = "-TargetDf '" + cTgtFile + "'".
  ELSE
    cTgtArg = "-TargetPf '" + cTgtFile + "'".

  RUN saveSettings.
  cLogFile = SESSION:TEMP-DIRECTORY + "dd_gen_inc.log".
  OS-DELETE VALUE(cLogFile) NO-ERROR.

  cCmd = 'powershell -NoProfile -ExecutionPolicy Bypass -Command "& '''
       + cScript + ''' -RemoteDf ''' + cSrcDf + ''' ' + cTgtArg
       + ' -DbDir ''' + cDbDir + ''' -DbName ''' + cDbName
       + ''' -StFile ''' + cStFile + ''' -OutDir ''' + cOutDir
       + ''' -MaxIndexesPerFile ' + STRING(iMaxIdx)
       + ' -Yes > ''' + cLogFile + ''' 2>&1"'.

  SESSION:SET-WAIT-STATE("general").
  RUN appendLog("Running Generate-IncrementalDf.ps1 (isolated comparison DBs)...").
  OS-COMMAND SILENT VALUE(cCmd).
  SESSION:SET-WAIT-STATE("").

  IF SEARCH(cLogFile) <> ? THEN
  DO:
    DEFINE VARIABLE cOutput AS LONGCHAR NO-UNDO.
    COPY-LOB FILE cLogFile TO cOutput NO-ERROR.
    RUN appendLog(STRING(SUBSTRING(cOutput, MAXIMUM(1, LENGTH(cOutput) - 14000), 14000))).
  END.
  ELSE
    RUN appendLog("Generate-IncrementalDf.ps1 finished.").
END PROCEDURE.

PROCEDURE initializeObject :
  DEFINE VARIABLE cVal        AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cBaseDir    AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cConfigFile AS CHARACTER NO-UNDO.
  DEFINE VARIABLE lCreateCfg  AS LOGICAL   NO-UNDO.

  cBaseDir = getProgramDir() + "database".
  OS-CREATE-DIR VALUE(cBaseDir).
  OS-CREATE-DIR VALUE(cBaseDir + "\st").
  OS-CREATE-DIR VALUE(cBaseDir + "\pf").
  OS-CREATE-DIR VALUE(cBaseDir + "\db").
  OS-CREATE-DIR VALUE(cBaseDir + "\df").

  cConfigFile = getProgramDir() + "tools\config.json".
  IF SEARCH(cConfigFile) = ? THEN
  DO:
    MESSAGE "Schema Tools configuration (tools\config.json) is not present." SKIP
            "Would you like to create it now?"
      VIEW-AS ALERT-BOX WARNING BUTTONS YES-NO UPDATE lCreateCfg.
    IF lCreateCfg THEN
      RUN VALUE(getProgramDir() + "dSchemaConfig.w") (OUTPUT lCreateCfg).
  END.

  DO WITH FRAME frSchemaTools:
    wSchemaTools:FONT = getFont("Default").
    FRAME frSchemaTools:FONT = getFont("Default").

    cVal = getRegistry("SchemaTools", "SrcDf").
    IF cVal <> ? THEN fiSrcDf:SCREEN-VALUE = cVal.

    cVal = getRegistry("SchemaTools", "TgtFile").
    IF cVal <> ? THEN fiTgtFile:SCREEN-VALUE = cVal.

    cVal = getRegistry("SchemaTools", "OutDir").
    fiOutDir:SCREEN-VALUE = (IF cVal <> ? AND cVal <> "" THEN cVal ELSE getProgramDir() + "database\df\incremental_out").

    cVal = getRegistry("SchemaTools", "MaxIndexes").
    fiMaxIdx:SCREEN-VALUE = (IF cVal <> ? AND cVal <> "" THEN cVal ELSE "10").

    cVal = getRegistry("SchemaTools", "PfFile").
    IF cVal <> ? AND cVal <> "" THEN
      fiPfFile:SCREEN-VALUE = cVal.

    cVal = getRegistry("SchemaTools", "DbDir").
    IF cVal <> ? AND cVal <> "" THEN
      fiDbDir:SCREEN-VALUE = cVal.
    ELSE
    DO:
      FILE-INFO:FILE-NAME = getProgramDir() + "database\db".
      IF FILE-INFO:FULL-PATHNAME <> ? THEN
        fiDbDir:SCREEN-VALUE = FILE-INFO:FULL-PATHNAME.
    END.

    cVal = getRegistry("SchemaTools", "DbName").
    IF cVal <> ? AND cVal <> "" THEN
      fiDbName:SCREEN-VALUE = cVal.
    ELSE IF NUM-DBS >= 1 THEN
      fiDbName:SCREEN-VALUE = LDBNAME(1).

    cVal = getRegistry("SchemaTools", "StFile").
    IF cVal <> ? AND cVal <> "" THEN
      fiStFile:SCREEN-VALUE = cVal.
    ELSE IF fiDbName:SCREEN-VALUE <> "" AND SEARCH(getProgramDir() + "database\st\" + fiDbName:SCREEN-VALUE + ".st") <> ? THEN
      fiStFile:SCREEN-VALUE = getProgramDir() + "database\st\" + fiDbName:SCREEN-VALUE + ".st".

    RUN appendLog("Ready. Isolated comparison DBs will be preserved under Local DB Folder (_inc_build_*).").
  END.
END PROCEDURE.

PROCEDURE refreshLocalDb :
  DEFINE VARIABLE cPfFile   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cDbDir    AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cStFile   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cDbName   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cScript   AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cLogFile  AS CHARACTER NO-UNDO.
  DEFINE VARIABLE cCmd      AS CHARACTER NO-UNDO.
  DEFINE VARIABLE lDeploy   AS LOGICAL   NO-UNDO.

  DO WITH FRAME frSchemaTools:
    ASSIGN
      cPfFile = TRIM(fiPfFile:SCREEN-VALUE)
      cDbDir  = RIGHT-TRIM(TRIM(fiDbDir:SCREEN-VALUE), "/\")
      cStFile = TRIM(fiStFile:SCREEN-VALUE)
      cDbName = TRIM(fiDbName:SCREEN-VALUE)
      lDeploy = (tbDeployOnly:SCREEN-VALUE = "yes").
  END.

  cScript = getProgramDir() + "tools\Refresh-LocalDb.ps1".
  IF SEARCH(cScript) = ? THEN
  DO:
    RUN appendLog("ERROR: Script not found: " + cScript).
    RETURN.
  END.

  IF cDbDir = "" OR cDbName = "" OR (NOT lDeploy AND cPfFile = "") THEN
  DO:
    RUN appendLog("ERROR: Provide Local DB Folder, DB Name, and Source .pf File.").
    RETURN.
  END.

  RUN saveSettings.
  cLogFile = SESSION:TEMP-DIRECTORY + "dd_refresh_db.log".
  OS-DELETE VALUE(cLogFile) NO-ERROR.

  cCmd = 'powershell -NoProfile -ExecutionPolicy Bypass -Command "& '''
       + cScript + ''' -DbDir ''' + cDbDir + ''' -DbName ''' + cDbName
       + ''' -StFile ''' + cStFile + ''' -PfFile ''' + cPfFile + ''''
       + (IF lDeploy THEN ' -DeployOnly' ELSE '')
       + ' -Yes > ''' + cLogFile + ''' 2>&1"'.

  SESSION:SET-WAIT-STATE("general").
  RUN appendLog("Running Refresh-LocalDb.ps1 ...").
  OS-COMMAND SILENT VALUE(cCmd).
  SESSION:SET-WAIT-STATE("").

  IF SEARCH(cLogFile) <> ? THEN
  DO:
    DEFINE VARIABLE cOutput AS LONGCHAR NO-UNDO.
    COPY-LOB FILE cLogFile TO cOutput NO-ERROR.
    RUN appendLog(STRING(SUBSTRING(cOutput, 1, 15000))).
  END.
  ELSE
    RUN appendLog("Refresh-LocalDb.ps1 finished.").
END PROCEDURE.

PROCEDURE saveSettings :
  DO WITH FRAME frSchemaTools:
    setRegistry("SchemaTools", "SrcDf",      TRIM(fiSrcDf:SCREEN-VALUE)).
    setRegistry("SchemaTools", "TgtFile",    TRIM(fiTgtFile:SCREEN-VALUE)).
    setRegistry("SchemaTools", "OutDir",     TRIM(fiOutDir:SCREEN-VALUE)).
    setRegistry("SchemaTools", "MaxIndexes", TRIM(fiMaxIdx:SCREEN-VALUE)).
    setRegistry("SchemaTools", "PfFile",     TRIM(fiPfFile:SCREEN-VALUE)).
    setRegistry("SchemaTools", "DbDir",      TRIM(fiDbDir:SCREEN-VALUE)).
    setRegistry("SchemaTools", "StFile",     TRIM(fiStFile:SCREEN-VALUE)).
    setRegistry("SchemaTools", "DbName",     TRIM(fiDbName:SCREEN-VALUE)).
  END.
END PROCEDURE.
