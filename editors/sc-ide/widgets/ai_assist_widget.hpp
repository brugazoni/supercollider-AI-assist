/*
    SuperCollider Qt IDE — AI Assist Widget
    Tabbed interface for sc-gen-rag integration.
*/

#pragma once

#include <QWidget>
#include <QTabWidget>
#include <QPlainTextEdit>
#include <QLineEdit>
#include <QPushButton>
#include <QCheckBox>
#include <QRadioButton>
#include <QButtonGroup>
#include <QComboBox>
#include <QLabel>
#include <QProgressBar>
#include <QProcess>
#include <QSlider>
#include <QPointer>
#include <QMap>
#include <QQueue>
#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QTemporaryFile>
#include <QMessageBox>
#include <QDialog>
#include <QList>
#include <QPair>
#include <QTextBrowser>
#include <QTextEdit>
#include <QListWidget>
#include <QProgressDialog>

namespace ScIDE {

class PostWindow;
class Document;
class PromptNavBar;

// SystemMessageDialog removed — replaced by reusable openSysMessageEditor()

class AiAssistWidget : public QWidget {
    Q_OBJECT

public:
    explicit AiAssistWidget(PostWindow* postWindow, QWidget* parent = nullptr);
    ~AiAssistWidget();
    void handleIdeShutdown();

public slots:
    void onMultitrackSessionStarted(const QString& sessionDir, qint64 startedEpochMs);
    void onMultitrackSessionStopped(const QString& sessionDir);
    void onDesignSynthClearedFromMixer();
    void connectDocumentSignals();
    void onSelectDesignMidiFromOutside(const QString& spec);
    void refreshDesignMidiControllers();
    void refreshAudioInputDevices();
    void onPerformerVoiceStateChanged(bool enabled, float volumeDb, int inputChannel);
    void logPerformanceTraceEvent(const QString& eventType, const QJsonObject& data,
                                  const QString& markdownSummary = QString(), bool writeMarkdownNote = false);

    PostWindow* postWindow() const { return mPostWindow; }

signals:
    void xAppendEvaluated(const QString& mode, int promptIndex, const QString& code);
    void xAppendMultitrackRecRequested();
    void designMidiSourcesUpdated(const QList<QPair<QString, QString>>& items, const QString& selectedSpec);
    void designMidiControllerSelected(const QString& spec);
    void performerVoiceEnabledRequested(bool enabled);
    void performerVoiceVolumeDbRequested(float db);
    void performerVoiceInputChannelRequested(int ch);

public slots:
    void setLastEvaluatedCode(const QString& code);
    void onPostWindowText(const QString& text);

private slots:
    // Generate tab
    void onPlanClicked();
    void onGenerateClicked();

    // Design tab
    void onDesignPlanClicked();
    void onDesignGenerateClicked();

    // Compose tab
    void onComposePlanClicked();
    void onComposeGenerateClicked();

    // Custom tab
    void onCustomGenerateClicked();
    void onCustomSysEditClicked();

    // Append tab
    void onAppendClicked();
    void onAutoExecuteToggled(bool checked);
    void onDictateToggled();
    void onDictateMuteToggled();
    void submitAppendForBlock(const QString& prompt, bool isAuto = false);
    void processAppendQueue();

    // Cross-Append tab
    void onXAppendClicked();
    void onXDictateToggled();
    void onXDictateMuteToggled();
    void submitCrossAppendForBlock(const QString& prompt, const QString& mode, bool isValidation = false, qint64 enqueuedAtMs = 0, bool reuseActiveTimer = false);
    void classifyAndSubmitCrossAppend(const QString& prompt, const QString& fallbackMode, bool isValidation = false, qint64 enqueuedAtMs = 0);
    void processXAppendQueue(bool logIfBusy = false);

    // Cross-Append validation buttons (Send / RAG / P presets / random corpus dice)
    void onXTestPresetClicked(const QString& key);
    void onXTestRandomCorpusClicked(const QString& key);
    void onXTestSendClicked(const QString& mode);
    void onXTestRagClicked(const QString& mode);
    void submitXRagValidation(const QString& prompt, const QString& mode, qint64 enqueuedAtMs = 0);

    // Fix tab
    void onFixClicked();

    // Remake tab
    void onRemakeClicked();

    // Learn tab
    void onLearnSendClicked();

    // Add to KB tab
    void onAddKbClicked();
    void onConsumeKbClicked();
    void onKbSourceEditClicked();

    // System message handlers (per-tab, per-stage)
    void onGenPlanSysClicked();
    void onGenCodeSysClicked();
    void onDesignPlanSysClicked();
    void onDesignCodeSysClicked();
    void onComposePlanSysClicked();
    void onComposeCodeSysClicked();
    void onAppSysClicked();
    void onFixSysClicked();
    void onRemSysClicked();
    void onLearnSysClicked();

    // Prompt History
    void onPromptHistoryClicked();

    // Process handling
    void onProcessFinished(int exitCode, QProcess::ExitStatus exitStatus);
    void applyRagFallback();
    void onErrorCheckTimeout();

    // Session Stats & Setup
    void onSessionStatsClicked();
    void onImportSessionClicked();
    void onSustainabilityClicked();
    void onBootupClicked();
    void onApiKeysClicked();
    void onStatusClicked();
    void onQueueClicked();
    void onCancelClicked();
    void onPerformancePanicResetClicked();
    void cancelActivePromptOnly();
    void onModelChanged(const QString& modelName);
    void onOpenRouterModelChanged(int index);
    void onOpenRouterBrowseClicked();
    void onOpenRouterDefaultsClicked();
    void fetchOpenRouterModels();
    void populateOpenRouterCombo(const QJsonArray& models);
    QString currentModelKey() const;
    void onTemperatureSliderChanged(int value);
    void onThinkingComboChanged(int index);

private:
    void createTabs();
    QWidget* createGenerateTab();
    QWidget* createDesignTab();
    QWidget* createComposeTab();
    QWidget* createCustomTab();
    QWidget* createAppendTab();
    QWidget* createCrossAppendTab();
    QWidget* createFixTab();
    QWidget* createRemakeTab();
    QWidget* createLearnTab();
    QWidget* createAddKbTab();

    QJsonObject basePayload() const;
    void runBackendCommand(const QString& command, const QJsonObject& data,
                           std::function<void(const QJsonObject&)> callback);
    void runPriorityBackendCommand(const QString& command, const QJsonObject& data,
                                   std::function<void(const QJsonObject&)> callback = nullptr);
    QString pythonPath() const;
    QString backendScriptPath() const;
    QString systemMessagesDir() const;
    void openSysMessageEditor(QStringList& selectedList);
    void saveSysMsgDefaults();
    void loadSysMsgDefaults();
    void saveOpenRouterDefaults();
    void loadOpenRouterDefaults();
    void selectOpenRouterSlot(int slot, bool activateProvider = true);
    void applyOpenRouterModelToCombo(const QString& modelId, bool triggerModelChanged = false);
    void updateOpenRouterSlotTooltips();
    QJsonObject activeModelCapabilities() const;
    void updateParameterControlsForActiveModel(bool preserveUserTemp = false,
                                               const QString& preferredThinking = QString());
    void setProcessingState(bool processing);
    void updateCancelButtonState();
    void updateLatestBlockFields();
    void evaluateCodeBlocks(const QString& code);
    void tryUpdateSessionStats();

    // Session persistence
    void saveSessionFor(Document* doc);
    void restoreSessionFor(const QString& filePath, bool forceNavRestore = false);
    bool hasSessionContent() const;
    bool hasApiKeyForModel(const QString& modelKey);
    bool hasApiKeyForCurrentModel();
    QString sessionFilePath(Document* doc) const;
    void clearSessionFields();

    // Prompt navigation bar helpers
    PromptNavBar* promptNavBar() const;
    int registerPromptNavBlock(Document* doc, const QString& mode, const QString& prompt,
                               int insertPos, const QString& codeText, const QString& model = QString());
    void removePromptNavEntry(Document* doc, int entryId);

    // Persistent daemon backend
    void startDaemon();
    void onDaemonFinished(int exitCode, QProcess::ExitStatus exitStatus);
    void handleDaemonResponse(const QByteArray& jsonLine);

    // Document lifecycle handlers
    void onDocumentSaved(Document* doc);
    void onDocumentShown(Document* doc, int pos, int selLen);
    void onDocumentClosed(Document* doc);

    // UI
    QTabWidget* mTabWidget;
    PostWindow* mPostWindow;
    QComboBox* mModelCombo;
    QRadioButton* mProviderDirectRadio;
    QRadioButton* mProviderOpenRouterRadio;
    QPushButton* mOpenRouterFastBtn;
    QPushButton* mOpenRouterBetterBtn;
    QComboBox* mOpenRouterCombo;
    QPushButton* mOpenRouterBrowseBtn;
    QPushButton* mOpenRouterDefaultsBtn;
    QJsonArray mOpenRouterModels;
    QString mOpenRouterFastModel = QStringLiteral("openai/gpt-6-luna");
    QString mOpenRouterBetterModel = QStringLiteral("openai/gpt-6.1-sol");
    int mActiveOpenRouterSlot = 0; // 0 = Fast, 1 = Better
    // OpenRouter model ID restored from a session before the (async) model list
    // was fetched. Re-applied once populateOpenRouterCombo() runs.
    QString mPendingOpenRouterModel;
    QPushButton* mPromptHistoryBtn;
    QPushButton* mSessionStatsBtn;
    QPushButton* mImportSessionBtn;
    QPushButton* mBootupBtn;
    QPushButton* mApiKeysBtn;
    QPushButton* mStatusBtn;
    QPushButton* mQueueBtn = nullptr;
    QPushButton* mCancelBtn = nullptr;
    QPushButton* mPanicResetBtn = nullptr;
    QPushButton* mEcoLabel;
    QLabel* mTotalWaitLabel;
    QProgressBar* mContextBar;
    QLabel* mContextLabel;
    QPushButton* mSustainabilityBtn;
    
    QLabel* mTempTitleLabel = nullptr;
    QSlider* mTempSlider;
    QLabel* mTempLabel;
    QLabel* mThinkingTitleLabel = nullptr;
    QComboBox* mThinkingCombo;
    QLabel* mParamInfoLabel = nullptr;
    QString mPendingThinkingSetting;
    QMap<QString, QJsonObject> mModelConfig;

    // Cached eco totals for the detail dialog
    double mEcoEnergy = 0.0;
    double mEcoGwp = 0.0;
    double mEcoAdpe = 0.0;
    double mEcoPe = 0.0;
    double mEcoWcf = 0.0;
    bool mEcoFb = false;

    // Generate tab widgets
    QPlainTextEdit* mGenPrompt;
    QCheckBox* mGenUseKb;
    QCheckBox* mGenIncludeEnding;
    QPushButton* mGenPlanBtn;
    QPushButton* mGenPlanSysBtn;
    QPushButton* mGenCodeSysBtn;
    QPlainTextEdit* mGenPlanOutput;
    QPushButton* mGenGenerateBtn;

    // Design tab widgets
    QPlainTextEdit* mDesignPrompt;
    QCheckBox* mDesignUseKb;
    QPushButton* mDesignPlanBtn;
    QPushButton* mDesignPlanSysBtn;
    QPushButton* mDesignCodeSysBtn;
    QPlainTextEdit* mDesignPlanOutput;
    QPushButton* mDesignGenerateBtn;

    // Compose tab widgets
    QPlainTextEdit* mComposePrompt;
    QCheckBox* mComposeUseKb;
    QPushButton* mComposePlanBtn;
    QPushButton* mComposePlanSysBtn;
    QPushButton* mComposeCodeSysBtn;
    QPlainTextEdit* mComposePlanOutput;
    QPushButton* mComposeGenerateBtn;

    // Custom tab widgets
    QPlainTextEdit* mCustomPrompt;
    QCheckBox* mCustomUseKb;
    QPushButton* mCustomSysBtn;
    QPushButton* mCustomGenerateBtn;

    // Append tab widgets
    QPlainTextEdit* mAppendPrompt;
    QPushButton* mAppendBtn;
    QPushButton* mSystemMsgBtnApp;
    QCheckBox* mAutoExecuteCheck;
    QCheckBox* mAppendUseKb;
    QPushButton* mDictateBtn;
    QPushButton* mDictateMuteBtn;
    QCheckBox* mAutoAppendCheck;
    QComboBox* mDictLangCombo;       // STT language selector (en, pt, es, auto-detect)
    QComboBox* mDictModelCombo;      // Whisper model size selector
    QComboBox* mDictMicCombo = nullptr;
    QPushButton* mDictMicRefreshBtn = nullptr;
    QComboBox* mDictNrCombo = nullptr;
    QTextEdit* mAutoAppendLog;       // dedicated log area for auto-append activity
    int mDictationBlockIndex = 0;     // monotonic counter for indexed dictation separators
    bool mDictating = false;
    bool mDictationTargetIsXAppend = true; // tab that started dictation (prevents prompt loss on tab switch)
    bool mDictationMuted = false;
    bool mDictationModelLoaded = false;
    bool mDictationLoading = false;
    QProgressDialog* mDictationLoadingDialog = nullptr;
    QWidget* mTopControlsWidget = nullptr;
    QLabel* mBootLoadingBanner = nullptr;
    QString mLastDictationBlock;
    QQueue<QString> mAppendQueue;

    // Live character-by-character streaming preview for STT dictation partials
    QPointer<QPlainTextEdit> mLiveDictationEditor;
    int mLiveDictationAnchorPos = -1;
    bool mLiveDictationActive = false;
    bool mLiveDictationFinalizing = false;
    QString mLiveDictationDisplayedText;
    QString mLiveDictationTargetText;
    QTimer* mLiveDictationRevealTimer = nullptr;
    void updateBootLoadingState(const QString& statusDetail = QString());
    void updateLiveDictationPartial(const QString& partialText);
    void advanceLiveDictationReveal();
    void renderLiveDictationPreview();
    void commitLiveDictationFinal(QPlainTextEdit* target, int blockIdx, const QString& finalText);
    void clearLiveDictationPreview();

    QString mRagFallbackCode;
    QString mPendingFallbackMode;
    bool mWaitingForErrorCheck = false;
    QTimer* mErrorCheckTimer = nullptr;
    bool mXErrorCheckInFlight = false;
    bool mXFallbackInFlight = false;
    QString mXCurrentCandidateCode;
    QString mXCurrentMode;
    QString mXCurrentOkTag;
    int mXCurrentFixAttempt = 0;
    int mXCurrentMaxFixAttempts = 0;
    QString mXLastInsertedChunk;
    QPointer<Document> mXLastNavDoc;
    int mXLastNavEntryId = 0;
    QTimer* mXPostErrorFixTimer = nullptr;
    void onMainServerErrorAutoFix();

    // Cross-Append tab widgets
    QPlainTextEdit* mXPrompt;
    QPushButton* mXAppendBtn;
    QRadioButton* mXAppendRadio;
    QRadioButton* mXComposeRadio;
    QRadioButton* mXDesignRadio;
    QRadioButton* mXGenerateRadio;
    QCheckBox* mXUseKbCheck;
    QCheckBox* mXLeanPromptCheck = nullptr;
    QCheckBox* mXAutoSwitchCheck = nullptr;
    QCheckBox* mXAutoFixCheck = nullptr;
    QCheckBox* mXMultitrackRecCheck = nullptr;
    QComboBox* mXAutoFixAttemptsCombo = nullptr;
    QPushButton* mXDictateBtn;
    QPushButton* mXDictateMuteBtn;
    QComboBox* mXDictLangCombo;
    QComboBox* mXDictModelCombo;
    QComboBox* mXDictMicCombo = nullptr;
    QPushButton* mXDictMicRefreshBtn = nullptr;
    QComboBox* mXDictNrCombo = nullptr;
    QComboBox* mXDesignMidiCombo = nullptr;
    QPushButton* mXDesignMidiRefreshBtn = nullptr;
    bool mUpdatingDeviceCombos = false;
    QList<QPair<QString, QString>> mDesignMidiItems;

    void populateMicCombos(const QJsonObject& payload);
    void populateDesignMidiCombos(const QString& yamlData);
    void applySelectedDesignMidiToLang(const QString& spec);
    void onMicSelectionChanged(QComboBox* sourceCombo);
    void onNoiseReductionChanged(QComboBox* sourceCombo);
    void onDesignMidiSelectionChanged(const QString& spec);
    QTextEdit* mXAutoAppendLog;
    int mXDictationBlockIndex = 0;

    // Live + final elapsed time counter next to sent prompt logs in X-Append
    QTimer* mXPromptElapsedTimer = nullptr;
    int mXPromptTimerSeq = 0;
    int mXActivePromptId = 0;
    qint64 mXActivePromptStartMs = 0;
    QString mXActivePromptToken;
    QString startXPromptTimer(qint64 startMs = 0);
    void updateXPromptTimerDisplay();
    double finishXPromptTimer(const QString& colorHex = QStringLiteral("#2ecc71"));

    // Regressive countdown timer for fixed-length Compose RAG failsafe blocks
    QLabel* mXComposeFailsafeTimerLabel = nullptr;
    QTimer* mXComposeFailsafeCountdownTimer = nullptr;
    int mXComposeFailsafeSeq = 0;
    int mXComposeFailsafeTotalSec = 0;
    qint64 mXComposeFailsafeEndMs = 0;
    QString mXComposeFailsafeToken;
    static double estimateComposeDurationSeconds(const QString& code);
    static QString formatMmSs(int totalSeconds);
    void startComposeFailsafeCountdown(const QString& code);
    void updateComposeFailsafeCountdown();
    void stopComposeFailsafeCountdown(bool finished = false);

    // Parallel Validation Server UI & process (X-Append)
    QLabel* mValServerStatusLabel = nullptr;
    QPushButton* mValServerConsoleToggleBtn = nullptr;
    QPushButton* mValServerRestartBtn = nullptr;
    QTextEdit* mValServerConsole = nullptr;
    QProcess* mValidationProcess = nullptr;
    QTimer* mValidationTimeoutTimer = nullptr;
    QString mValidationOutputBuffer;
    bool mValidationReady = false;
    bool mValidationBusy = false;
    std::function<void(bool, const QString&)> mValidationCallback;
    struct ValidationRequest {
        QString code;
        QString mode;
        QStringList execBlocks;
        QString consolidatedBlock;
        bool isRagBatch = false;
        bool highPriority = false;
        std::function<void(bool, const QString&)> callback;
    };
    QList<ValidationRequest> mValidationQueue;

    void startValidationServer();
    void stopValidationServer();
    void handleValidationServerOutput(const QString& chunk);
    void processValidationQueue();
    void shiftActiveStreamOffsets(Document* doc, int insertPos, int deltaLen);
    void validateCodeOnParallelServer(const QString& code, const QString& mode,
                                      std::function<void(bool valid, const QString& errorMsg)> callback,
                                      bool highPriority = false);
    void validateAndCommitOrFixXAppend(const QString& candidateCode, const QString& mode,
                                       const QString& okTag, const QString& fallbackCode,
                                       int fixAttempt, int maxFixAttempts);

    // Cross-Append job queue. Dictation and validation jobs share this queue so
    // they are serialized through the single daemon exactly like voice blocks.
    enum class XJobKind { Dictation, ValidationSend, ValidationRag };
    struct XAppendJob {
        QString prompt;
        QString mode;
        XJobKind kind = XJobKind::Dictation;
        qint64 enqueuedAtMs = 0;
        bool autoSwitch = false;
    };
    QQueue<XAppendJob> mXAppendQueue;

    // High-priority instant performance RAG trigger queue (preempts LLM backlog,
    // validates every block on the Validation Server, retries on failure, and tracks dirty blocks)
    struct InstantRagTrigger {
        QString mode;
        qint64 triggeredAtMs = 0;
    };
    QQueue<InstantRagTrigger> mXInstantRagQueue;
    bool mXInstantRagInFlight = false;
    void processXInstantRagQueue();
    void runInstantRagTrigger(const QString& mode, qint64 triggeredAtMs, int attempt = 0,
                              const QStringList& triedFingerprints = QStringList());

    // Failsafe RAG verification & queueing pipeline (Gate 1 + Gate 2 on Val Server)
    struct PendingRagCandidate {
        QString code;
        QString prompt;
        QString hintMode;
        bool alreadyValidatedGate1 = false;
    };
    QQueue<PendingRagCandidate> mRagVerifyQueue;
    PendingRagCandidate mActiveRagCandidate;
    bool mRagVerifyInFlight = false;
    int mSessionDuplicateRagCount = 0;
    QString mPendingAppendRagCode;
    QString mPendingAppendRagPrompt;
    QString mXCurrentPrompt;
    QString mXLastSentPrompt;
    QString mXCurrentModel;
    void enqueueRagCandidate(const QString& code, const QString& prompt,
                             const QString& hintMode, bool alreadyValidatedGate1);
    void processRagVerifyQueue();
    void validateRagExecutableBlocksOnServer(const QStringList& execBlocks,
                                             const QString& consolidatedBlock,
                                             const QString& mode,
                                             std::function<void(bool valid, const QString& errorMsg)> callback);

    // Validation preset prompts ("P" buttons), keyed "send_append", "rag_design", ...
    // Persisted in sc-gen-rag/xappend_test_prompts.json across sessions.
    QMap<QString, QString> mXTestPrompts;
    QVector<QJsonObject> mXCorpusFragments;
    QString xTestPromptsFilePath() const;
    QString xCorpusFilePath() const;
    bool loadXCorpusFragments();
    void loadXTestPrompts();
    void saveXTestPrompts();
    QWidget* createXTestCell(const QString& kind, const QString& mode, const QString& label);
    void appendXHistoryBlock(const QString& block);
    void runRagFailsafeCode(const QString& code, const QString& mode, std::function<void()> onDone,
                            const QString& prompt = QString());

    // Per-mode OpenRouter model overrides for X-Append (overrides global top-menu model when active)
    struct XModeModelOverride {
        QString fastModel = QStringLiteral("openai/gpt-6-luna");
        QString betterModel = QStringLiteral("openai/gpt-6.1-sol");
        int activeSlot = -1; // -1 = Global (top menu), 0 = Fast, 1 = Better
        QPushButton* fastBtn = nullptr;
        QPushButton* betterBtn = nullptr;
        QPushButton* configBtn = nullptr;
        QPushButton* statusBtn = nullptr;
    };
    QMap<QString, XModeModelOverride> mXModeModelOverrides; // keys: "append", "compose", "design", "generate"

    // Named X-Append presets changing all 4 modes' Fast/Better models and active slots at once
    struct XAppendPresetModeConfig {
        QString fastModel = QStringLiteral("openai/gpt-6-luna");
        QString betterModel = QStringLiteral("openai/gpt-6.1-sol");
        int activeSlot = 0; // -1 = Global, 0 = Fast, 1 = Better
    };
    struct XAppendPreset {
        QString name;
        QString description;
        bool leanPrompt = false;
        bool useKb = true;
        QMap<QString, XAppendPresetModeConfig> modes; // keys: "append", "compose", "design", "generate"
    };
    QList<XAppendPreset> mXAppendPresets;
    QString mActiveXPresetName;
    QComboBox* mXPresetCombo = nullptr;
    QPushButton* mXPresetNewBtn = nullptr;
    QPushButton* mXPresetEditBtn = nullptr;
    QPushButton* mXPresetDeleteBtn = nullptr;

    void initXModeModelOverrides();
    static QList<XAppendPreset> builtInXAppendPresets();
    void initDefaultXAppendPresets();
    QJsonObject captureCurrentXModesJson() const;
    void refreshXPresetCombo();
    void applyXAppendPreset(const QString& presetName, bool logChange = true, bool saveDefaults = true);
    void syncXPresetComboToCurrentModes();
    void onXCheckboxPresetSync();
    void onXPresetComboActivated(int index);
    void onXPresetNewClicked();
    void onXPresetEditClicked();
    void onXPresetDeleteClicked();
    QString currentXAppendMode() const;
    void selectXAppendModeRadio(const QString& mode);
    QString effectiveXAppendModelKey(const QString& mode) const;
    QWidget* createXModeModelCell(const QString& mode);
    void onXModeModelSlotClicked(const QString& mode, int slot);
    void onXModeModelConfigClicked(const QString& mode);
    void updateXModeModelUi(const QString& mode);
    void updateAllXModeModelUi();

    // Fix tab widgets
    QPlainTextEdit* mFixBlock;
    QPlainTextEdit* mFixStackTrace;
    QPushButton* mFixBtn;
    QPushButton* mSystemMsgBtnFix;

    // Remake tab widgets
    QPlainTextEdit* mRemakeBlock;
    QPlainTextEdit* mRemakePrompt;
    QPushButton* mRemakeBtn;
    QPushButton* mSystemMsgBtnRem;

    // Learn tab widgets
    QPlainTextEdit* mLearnHistory;
    QLineEdit* mLearnPrompt;
    QPushButton* mLearnSendBtn;
    QPushButton* mSystemMsgBtnLearn;

    // Add to KB tab widgets
    QPlainTextEdit* mKbBlock;
    QPlainTextEdit* mKbDescription;
    QPushButton* mKbAddBtn;
    QPushButton* mKbConsumeBtn;

    // State
    QString mLastEvaluatedCode;
    QString mLastStackTrace;
    QString mCompositionState;
    QString mLearnChatHistory;
    QString mFullStatusText;
    QPointer<Document> mLastActiveDocument;

    // Per-tab system message selections
    QStringList mGenPlanSysMsgs;
    QStringList mGenCodeSysMsgs;
    QStringList mDesignPlanSysMsgs;
    QStringList mDesignCodeSysMsgs;
    QStringList mComposePlanSysMsgs;
    QStringList mComposeCodeSysMsgs;
    QStringList mAppendSysMsgs;
    QStringList mFixSysMsgs;
    QStringList mRemakeSysMsgs;
    QStringList mLearnSysMsgs;
    QStringList mCustomSelectedSysMsgs;

    // Legacy per-command process (for sync startup commands)
    QProcess* mCurrentProcess;
    QByteArray mCurrentOutput;
    QByteArray mCurrentErrorOutput;
    std::function<void(const QJsonObject&)> mCurrentCallback;

    // Persistent daemon process
    QProcess* mDaemonProcess = nullptr;
    QByteArray mDaemonOutputBuffer;
    bool mDaemonReady = false;
    bool mDaemonBusy = false;
    int mRequestSeq = 0;
    int mActiveRequestId = 0;
    QHash<int, std::function<void(const QJsonObject&)>> mPriorityCallbacks;

    // Two-Lane Parallel API Processing (Strategy B: TTFT-First Live Editor Stream + RAM Buffer)
    struct ParallelDaemonJob {
        int reqId = 0;
        QString command;
        QString lane;          // "heavy" (compose/design/generate) or "fast" (append)
        QString mode;
        QString prompt;
        QString model;
        QString previewHeader;
        QString stageStatus;
        qint64 startedAtMs = 0;
        int ttftMs = -1;
        QString streamBuffer;  // RAM buffer while another job holds the live editor stream
        int streamedChars = 0;
        bool ownsEditorStream = false;
        std::function<void(const QJsonObject&, bool /*ownsEditorStream*/, int /*ttftMs*/, qint64 /*startedAtMs*/)> callback;
    };
    QHash<int, ParallelDaemonJob> mParallelJobs;
    int mHeavyLaneReqId = 0;
    int mFastLaneReqId = 0;
    int mActiveEditorStreamReqId = 0;

    // Finished parallel API results waiting for the short (~0.5s) serialized validation/eval phase
    struct PendingXCommit {
        QJsonObject result;
        QString mode;
        QString prompt;
        QString model;
        QString okTag;
        bool useLeanPrompt = false;
        bool ownedStream = false;
        int ttftMs = -1;
        qint64 startedAtMs = 0;
    };
    QQueue<PendingXCommit> mPendingXCommitQueue;
    void finalizeParallelCrossAppendResult(const PendingXCommit& commit);
    void drainPendingXCommits();

    static bool isHeavyXAppendMode(const QString& mode);
    bool isXAppendLaneFree(const QString& mode) const;
    int runParallelBackendCommand(
        const QString& command,
        const QJsonObject& data,
        const QString& lane,
        const QString& mode,
        const QString& prompt,
        const QString& model,
        const QString& previewHeader,
        std::function<void(const QJsonObject&, bool, int, qint64)> callback);
    void handleParallelStreamDelta(const QString& targetStr, int reqId, const QString& delta);
    void promoteBufferedStreamToEditor();
    void cancelParallelJob(int reqId);
    void updateParallelStatusText();

    // Cosmetic token streaming (plan textbox + SC code editor preview)
    enum class StreamTarget { None, Plan, Code };
    StreamTarget mStreamTarget = StreamTarget::None;
    QPointer<QPlainTextEdit> mStreamPlanBox;
    QPointer<Document> mStreamDoc;
    int mStreamOuterStartPos = -1;
    int mStreamStartPos = -1;
    int mStreamEndPos = -1;
    int mStreamOuterEndPos = -1;
    QString mStreamPendingHeader;
    bool mStreamHasInserted = false;
    bool mStreamInsertBeforeHistoryEnd = true;

    // For X-Append: tracks the previewed/committed block currently undergoing validation
    QPointer<Document> mXStreamDoc;
    int mXStreamOuterStart = -1;
    int mXStreamBlockStart = -1;
    int mXStreamBlockLen = 0;
    int mXStreamOuterLen = 0;

    void beginStreamTarget(StreamTarget target,
                           QPlainTextEdit* planBox = nullptr,
                           const QString& headerPreview = QString(),
                           bool insertBeforeHistoryEnd = true);
    void appendStreamDelta(const QString& targetStr, int reqId, const QString& delta);
    int commitStreamedCodeBlock(Document* doc, const QString& finalBlockWithHeader,
                                bool insertBeforeHistoryEnd, int& outLen,
                                int* outOuterStart = nullptr, int* outOuterLen = nullptr);
    void clearActiveStreamPreview();
    void flashFailedBlockRedAndRemove(Document* doc, int startPos, int length,
                                      std::function<void()> onRemoved);

    // X-Append persistent Performer Voice live audio output controls
    QPushButton* mXVoiceOutBtn = nullptr;
    QSlider* mXVoiceVolSlider = nullptr;
    QLabel* mXVoiceDbLabel = nullptr;
    QComboBox* mXVoiceInCombo = nullptr;
};

} // namespace ScIDE

