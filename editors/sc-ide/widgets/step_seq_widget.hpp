/*
    SuperCollider Qt IDE — Adaptive Design Step Sequencer & MIDI FX
    Copyright (c) 2026 SuperCollider AI-Assist Contributors

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/

#pragma once

#include "perf_mixer_widget.hpp"
#include "util/docklet.hpp"

#include <QComboBox>
#include <QFrame>
#include <QHBoxLayout>
#include <QJsonArray>
#include <QJsonObject>
#include <QLabel>
#include <QPair>
#include <QPushButton>
#include <QScrollArea>
#include <QSlider>
#include <QSpinBox>
#include <QSplitter>
#include <QTabWidget>
#include <QTextEdit>
#include <QUdpSocket>
#include <QVector>
#include <QWidget>

namespace ScIDE {

class ScProcess;
class ScServer;

struct StepSeqStepState {
    bool active = false;
    int note = 60;
    int vel = 100;
    float gate = 1.0f;
    float prob = 1.0f;
    int ccVal = -1; // -1 = off, 0..127 = active
    int ratchet = 1; // 1..4
};

struct StepSeqMidiFxState {
    // 1. Scale Quantizer & Range Fold
    bool scaleEnabled = true;
    int scaleRoot = 0;       // 0=C .. 11=B
    int scaleIdx = 1;        // 0..10
    int scaleTranspose = 0;  // -24..+24
    int scaleFoldMin = 36;   // 0..120
    int scaleFoldMax = 84;   // 7..127

    // 2. Chord Generator
    bool chordEnabled = false;
    int chordVoicing = 2;    // 0=Oct, 1=5th, 2=Triad, 3=7th, 4=9th, 5=Sus4, 6=Cluster
    int chordInversion = 0;  // -2..+2
    float chordStrumMs = 12.0f;
    float chordVelDecay = 0.85f;

    // 3. Arpeggiator
    bool arpEnabled = false;
    int arpMode = 0;         // 0=Up, 1=Down, 2=Up/Dn, 3=Random, 4=Order
    int arpOctaves = 2;      // 1..4
    int arpRateMult = 2;     // 1..4
    float arpGate = 0.70f;   // 0.15..1.0

    // 4. Humanizer
    bool humanEnabled = false;
    float humanJitterMs = 8.0f;
    float humanVelRand = 14.0f;
    float humanAccent = 0.35f;
    float humanProb = 1.0f;

    // 5. MIDI Echo
    bool echoEnabled = false;
    int echoRepeats = 3;
    float echoDelayMs = 180.0f;
    float echoVelDecay = 0.65f;
    int echoPitchShift = 7;
};

struct StepSeqInstanceSummary {
    QString label;
    QString prefix;
    bool playing = false;
    float bpm = 120.0f;
    int numSteps = 4;
    int activeVoices = 0;
};

struct StepSeqState {
    bool designActive = false;
    QString designLabel;
    QString designPrefix;

    bool playing = false;
    float bpm = 120.0f;
    int divIdx = 2;       // 0=1/4, 1=1/8, 2=1/16, 3=1/8T, 4=1/16T, 5=1/32
    int numSteps = 4;     // 1 .. 16 (starts with 4 steps)
    int dirMode = 0;      // 0=Fwd, 1=Rev, 2=PingPong, 3=Rand, 4=Euclid
    float swing = 0.0f;
    float gateScale = 0.75f;
    int octaveShift = 0;
    int midiChan = 0;
    int targetCcNum = 74;
    int euclidHits = 5;

    QVector<QPair<int, int>> designZones;
    QVector<QPair<QString, int>> designCcTargets;
    StepSeqStepState steps[16];
    StepSeqMidiFxState fx;
};

class StepPitchControl : public QWidget {
    Q_OBJECT
public:
    explicit StepPitchControl(int initialNote = 60, QWidget* parent = nullptr);
    void setNote(int note, bool emitSignal = false);
    int note() const { return mNote; }

signals:
    void noteChanged(int newNote);

protected:
    void paintEvent(QPaintEvent*) override;
    void mousePressEvent(QMouseEvent*) override;
    void mouseMoveEvent(QMouseEvent*) override;
    void mouseReleaseEvent(QMouseEvent*) override;
    void wheelEvent(QWheelEvent*) override;

private:
    int mNote = 60;
    bool mDragging = false;
    int mDragStartY = 0;
    int mDragStartNote = 60;
};

class StepColumnWidget : public QFrame {
    Q_OBJECT
public:
    explicit StepColumnWidget(int stepIndex, QWidget* parent = nullptr);

    void syncFromState(const StepSeqStepState& st, bool inLength, bool isPlayhead);
    void setPlayhead(bool isPlayhead);

signals:
    void stepEdited(int stepIndex, const StepSeqStepState& newState);

private:
    void emitCurrentState();
    void updateStyle();

    int mStepIndex = 0;
    bool mInLength = true;
    bool mIsPlayhead = false;
    bool mUpdatingUi = false;

    StepSeqStepState mState;
    QLabel* mIndexLabel;
    QPushButton* mGateBtn;
    StepPitchControl* mPitchCtrl;
    QSlider* mVelSlider;
    QLabel* mVelLabel;
    QPushButton* mRatchetBtn;
    QSlider* mCcSlider;
    QLabel* mCcLabel;
    QPushButton* mProbBtn;
};

class StepSeqMidiFxInspector : public QWidget {
    Q_OBJECT
public:
    explicit StepSeqMidiFxInspector(QWidget* parent = nullptr);
    void syncFromState(const StepSeqMidiFxState& fx);

signals:
    void fxParamChanged(const QString& slot, const QString& param, float value);
    void fxResetRequested(const QString& slot);

private:
    QWidget* createScaleCard();
    QWidget* createChordCard();
    QWidget* createArpCard();
    QWidget* createHumanCard();
    QWidget* createEchoCard();

    bool mUpdatingUi = false;
    QTabWidget* mTabs;

    // Scale Quantizer
    QPushButton* mScaleEnableBtn;
    QComboBox* mScaleRootCombo;
    QComboBox* mScaleTypeCombo;
    MixerRotaryKnob* mScaleTransKnob;
    MixerRotaryKnob* mScaleMinKnob;
    MixerRotaryKnob* mScaleMaxKnob;

    // Chord Generator
    QPushButton* mChordEnableBtn;
    QComboBox* mChordVoicingCombo;
    MixerRotaryKnob* mChordInvKnob;
    MixerRotaryKnob* mChordStrumKnob;
    MixerRotaryKnob* mChordVelDecayKnob;

    // Arpeggiator
    QPushButton* mArpEnableBtn;
    QComboBox* mArpModeCombo;
    MixerRotaryKnob* mArpOctKnob;
    MixerRotaryKnob* mArpRateKnob;
    MixerRotaryKnob* mArpGateKnob;

    // Humanizer
    QPushButton* mHumanEnableBtn;
    MixerRotaryKnob* mHumanJitterKnob;
    MixerRotaryKnob* mHumanVelRandKnob;
    MixerRotaryKnob* mHumanAccentKnob;
    MixerRotaryKnob* mHumanProbKnob;

    // MIDI Echo
    QPushButton* mEchoEnableBtn;
    MixerRotaryKnob* mEchoRepeatsKnob;
    MixerRotaryKnob* mEchoDelayKnob;
    MixerRotaryKnob* mEchoDecayKnob;
    MixerRotaryKnob* mEchoPitchKnob;
};

class StepSeqWidget : public QWidget {
    Q_OBJECT
public:
    explicit StepSeqWidget(ScProcess* scLang, ScServer* scServer, QWidget* parent = nullptr);

    void setMidiSourcesList(const QList<QPair<QString, QString>>& items, const QString& selectedSpec);

signals:
    void midiControllerSelected(const QString& spec);
    void refreshMidiControllersRequested();
    void traceEventRecorded(const QString& eventType, const QJsonObject& data, const QString& markdownSummary);

public slots:
    void onXAppendEvaluated(const QString& mode, int promptIndex, const QString& code);
    void selectTargetDesignSynth(const QString& trackId, const QString& label);
    void selectMidiControllerFromOutside(const QString& spec);
    void onMultitrackSessionStarted(const QString& sessionDir, qint64 startedEpochMs);
    void onMultitrackSessionStopped(const QString& sessionDir);

private slots:
    void onScLangResponse(const QString& selector, const QString& data);
    void onServerRunningChanged(bool running, const QString& hostName, int port, bool unresponsive);
    void onOscDatagrams();

private:
    void handleSyncPayload(const QString& yamlData);
    void handleStepsSyncPayload(const QString& yamlData);
    void handleMidiBoundPayload(const QString& yamlData);
    void recordTraceEvent(const QString& eventType, const QString& consoleMsg, const QJsonObject& extra = QJsonObject(), bool forwardToSessionLog = false);
    void flushTraceToSessionDir() const;
    void sendTransportToLang();
    void sendStepToLang(int idx, const StepSeqStepState& st);
    void sendLangRequest(const QString& cmd, const QString& data = QString());
    void refreshUiFromState();
    void rebuildSynthTabs();

    ScProcess* mLang;
    ScServer* mServer;
    QUdpSocket* mOscSocket;
    int mOscPort = 0;

    StepSeqState mState;
    QVector<StepSeqInstanceSummary> mInstances;
    QHash<QString, int> mInstancePlayheads;
    int mCurrentPlayhead = -1;
    bool mUpdatingUi = false;

    // Parallel Per-Synth Sequencer Tab Bar
    QWidget* mSynthTabsWidget = nullptr;
    QHBoxLayout* mSynthTabsLayout = nullptr;

    // Header Controls
    QLabel* mDesignBadgeLabel;
    QPushButton* mPlayBtn;
    QPushButton* mPanicBtn;
    QSpinBox* mBpmSpin;
    QComboBox* mDivCombo;
    QPushButton* mStepRemoveBtn;
    QLabel* mStepsLabel;
    QPushButton* mStepAddBtn;
    QComboBox* mDirCombo;
    QSpinBox* mSwingSpin;
    QSpinBox* mGateSpin;
    QComboBox* mOctaveCombo;
    QPushButton* mFxToggleBtn;
    QPushButton* mSyncBtn;

    // Adaptive Design Bar
    QLabel* mZonesLabel;
    QComboBox* mCcTargetCombo;
    QPushButton* mAdaptBtn;
    QComboBox* mPresetCombo;
    QPushButton* mApplyPresetBtn;
    QPushButton* mRandomizeBtn;
    QComboBox* mMidiCtrlCombo;
    QPushButton* mMidiRefreshBtn;

    // Main Splitter: 16-Step Grid + MIDI FX Inspector
    QSplitter* mSplitter;
    QScrollArea* mGridScroll;
    QWidget* mGridContainer;
    QLabel* mNoDesignHintLabel;
    StepColumnWidget* mStepCols[16];
    StepSeqMidiFxInspector* mFxInspector;

    // Live Observability & Traceability
    QLabel* mBoundMidiLabel;
    QLabel* mCountersLabel;
    QLabel* mLastTransformLabel;
    QPushButton* mTraceToggleBtn;
    QTextEdit* mTraceConsole;
    QJsonArray mTraceEvents;
    QString mRecSessionDir;
    qint64 mRecStartEpochMs = 0;
    int mActiveVoices = 0;
    int mTotalNotesSent = 0;
    int mTotalCcSent = 0;
    QString mBoundMidiSummary = QStringLiteral("Pending");
};

class StepSeqDocklet : public Docklet {
    Q_OBJECT
public:
    explicit StepSeqDocklet(ScProcess* scLang, ScServer* scServer, QWidget* parent = nullptr);
    StepSeqWidget* stepSeqWidget() const { return mStepSeqWidget; }

private:
    StepSeqWidget* mStepSeqWidget;
};

} // namespace ScIDE
