/*
    SuperCollider Qt IDE — Adaptive Design Step Sequencer & MIDI FX
    Copyright (c) 2026 SuperCollider AI-Assist Contributors

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/

#include "step_seq_widget.hpp"
#include "util/flow_layout.hpp"
#include "../core/sc_process.hpp"
#include "../core/sc_server.hpp"

#include <QApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGridLayout>
#include <QHBoxLayout>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMouseEvent>
#include <QPainter>
#include <QRegularExpression>
#include <QTimer>
#include <QVBoxLayout>
#include <QWheelEvent>

#include <cmath>
#include <cstring>
#include <osc/OscReceivedElements.h>
#include <yaml-cpp/yaml.h>

namespace ScIDE {

namespace {

QString formatMidiNote(int note) {
    static const char* names[12] = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" };
    int n = qBound(0, note, 127);
    int oct = (n / 12) - 1;
    return QString("%1%2").arg(names[n % 12]).arg(oct);
}

QWidget* makeMidiFxCard(const QString& title, const QColor& accent,
                          QPushButton*& outEnableBtn, QPushButton*& outResetBtn, QGridLayout*& outGrid) {
    QFrame* card = new QFrame;
    card->setStyleSheet(QString(
        "QFrame { background-color: #161b22; border: 1px solid #30363d; border-radius: 5px; }"
    ));
    QVBoxLayout* lay = new QVBoxLayout(card);
    lay->setContentsMargins(5, 3, 5, 3);
    lay->setSpacing(2);

    QHBoxLayout* hdr = new QHBoxLayout;
    hdr->setContentsMargins(0, 0, 0, 0);
    hdr->setSpacing(3);

    QLabel* titleLbl = new QLabel(title);
    titleLbl->setStyleSheet(QString("QLabel { color: %1; font-weight: bold; font-size: 9px; border: none; }").arg(accent.name()));
    hdr->addWidget(titleLbl);
    hdr->addStretch();

    outResetBtn = new QPushButton(QObject::tr("Rst"));
    outResetBtn->setFixedSize(24, 15);
    outResetBtn->setToolTip(QObject::tr("Reset parameters to default"));
    outResetBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 8px; }"
        "QPushButton:hover { color: #e6edf3; border-color: #58a6ff; }");
    hdr->addWidget(outResetBtn);

    outEnableBtn = new QPushButton(QObject::tr("ON"));
    outEnableBtn->setCheckable(true);
    outEnableBtn->setFixedSize(26, 15);
    outEnableBtn->setStyleSheet(QString(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 8px; font-weight: bold; }"
        "QPushButton:checked { background: %1; color: #0d1117; border-color: %1; }").arg(accent.name()));
    hdr->addWidget(outEnableBtn);

    lay->addLayout(hdr);
    outGrid = new QGridLayout;
    outGrid->setContentsMargins(0, 1, 0, 0);
    outGrid->setHorizontalSpacing(4);
    outGrid->setVerticalSpacing(2);
    lay->addLayout(outGrid);
    return card;
}

QWidget* makeComboCell(const QString& labelText, QComboBox*& outCombo, const QStringList& items) {
    QWidget* box = new QWidget;
    box->setStyleSheet("QWidget { border: none; }");
    QVBoxLayout* lay = new QVBoxLayout(box);
    lay->setContentsMargins(0, 0, 0, 0);
    lay->setSpacing(1);

    outCombo = new QComboBox;
    outCombo->addItems(items);
    outCombo->setFixedHeight(18);
    outCombo->setStyleSheet(
        "QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0px 4px; }");
    QLabel* lbl = new QLabel(labelText);
    lbl->setAlignment(Qt::AlignCenter);
    lbl->setStyleSheet("QLabel { color: #8b949e; font-size: 8px; border: none; }");

    lay->addWidget(outCombo);
    lay->addWidget(lbl);
    return box;
}

} // namespace

// ============================================================================
// StepPitchControl
// ============================================================================

StepPitchControl::StepPitchControl(int initialNote, QWidget* parent)
    : QWidget(parent), mNote(qBound(0, initialNote, 127)) {
    setFixedSize(44, 19);
    setCursor(Qt::SizeVerCursor);
    setToolTip(tr("Drag vertically or scroll mouse wheel to change pitch (Shift+wheel = octave)"));
}

void StepPitchControl::setNote(int note, bool emitSignal) {
    int clamped = qBound(0, note, 127);
    if (mNote == clamped)
        return;
    mNote = clamped;
    update();
    if (emitSignal)
        emit noteChanged(mNote);
}

void StepPitchControl::paintEvent(QPaintEvent*) {
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.setPen(QPen(QColor(0x30363d), 1));
    p.setBrush(QColor(0x21262d));
    p.drawRoundedRect(rect().adjusted(0, 0, -1, -1), 3, 3);

    p.setPen(QColor(0x7fb3d5));
    QFont f = font();
    f.setFamily(QStringLiteral("Consolas"));
    f.setPointSize(8);
    f.setBold(true);
    p.setFont(f);
    p.drawText(rect(), Qt::AlignCenter, formatMidiNote(mNote));
}

void StepPitchControl::mousePressEvent(QMouseEvent* e) {
    if (e->button() == Qt::LeftButton) {
        mDragging = true;
        mDragStartY = e->pos().y();
        mDragStartNote = mNote;
    }
}

void StepPitchControl::mouseMoveEvent(QMouseEvent* e) {
    if (!mDragging)
        return;
    int dy = mDragStartY - e->pos().y();
    int delta = dy / 4;
    setNote(mDragStartNote + delta, true);
}

void StepPitchControl::mouseReleaseEvent(QMouseEvent*) {
    mDragging = false;
}

void StepPitchControl::wheelEvent(QWheelEvent* e) {
    int step = (e->modifiers() & Qt::ShiftModifier) ? 12 : 1;
    int dir = (e->angleDelta().y() >= 0) ? 1 : -1;
    setNote(mNote + (dir * step), true);
    e->accept();
}

// ============================================================================
// StepColumnWidget
// ============================================================================

StepColumnWidget::StepColumnWidget(int stepIndex, QWidget* parent)
    : QFrame(parent), mStepIndex(stepIndex) {
    setFixedWidth(50);
    QVBoxLayout* lay = new QVBoxLayout(this);
    lay->setContentsMargins(3, 3, 3, 3);
    lay->setSpacing(2);

    mIndexLabel = new QLabel(QString::number(stepIndex + 1).rightJustified(2, QLatin1Char('0')));
    mIndexLabel->setAlignment(Qt::AlignCenter);
    mIndexLabel->setFixedHeight(12);
    lay->addWidget(mIndexLabel);

    mGateBtn = new QPushButton(tr("ON"));
    mGateBtn->setCheckable(true);
    mGateBtn->setFixedHeight(18);
    connect(mGateBtn, &QPushButton::toggled, this, [this](bool on) {
        if (mUpdatingUi) return;
        mState.active = on;
        mGateBtn->setText(on ? tr("ON") : tr("--"));
        updateStyle();
        emitCurrentState();
    });
    lay->addWidget(mGateBtn);

    mPitchCtrl = new StepPitchControl(60);
    connect(mPitchCtrl, &StepPitchControl::noteChanged, this, [this](int n) {
        if (mUpdatingUi) return;
        mState.note = n;
        emitCurrentState();
    });
    lay->addWidget(mPitchCtrl, 0, Qt::AlignCenter);

    mVelSlider = new QSlider(Qt::Vertical);
    mVelSlider->setRange(1, 127);
    mVelSlider->setValue(100);
    mVelSlider->setFixedHeight(36);
    mVelSlider->setToolTip(tr("Step Velocity (1..127)"));
    connect(mVelSlider, &QSlider::valueChanged, this, [this](int v) {
        if (mUpdatingUi) return;
        mState.vel = v;
        mVelLabel->setText(QString("V:%1").arg(v));
        emitCurrentState();
    });
    lay->addWidget(mVelSlider, 0, Qt::AlignHCenter);

    mVelLabel = new QLabel(QStringLiteral("V:100"));
    mVelLabel->setAlignment(Qt::AlignCenter);
    mVelLabel->setStyleSheet("QLabel { color: #8b949e; font-size: 8px; border: none; }");
    lay->addWidget(mVelLabel);

    QHBoxLayout* modRow = new QHBoxLayout;
    modRow->setContentsMargins(0, 0, 0, 0);
    modRow->setSpacing(2);

    mRatchetBtn = new QPushButton(QStringLiteral("R1"));
    mRatchetBtn->setFixedHeight(16);
    mRatchetBtn->setToolTip(tr("Step Ratchet repeats (1x..4x)"));
    mRatchetBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #aeb6bf; border: 1px solid #30363d; border-radius: 3px; font-size: 8px; padding: 0 2px; }");
    connect(mRatchetBtn, &QPushButton::clicked, this, [this]() {
        if (mUpdatingUi) return;
        mState.ratchet = (mState.ratchet % 4) + 1;
        mRatchetBtn->setText(QString("R%1").arg(mState.ratchet));
        emitCurrentState();
    });
    modRow->addWidget(mRatchetBtn);

    mProbBtn = new QPushButton(QStringLiteral("100%"));
    mProbBtn->setFixedHeight(16);
    mProbBtn->setToolTip(tr("Click to cycle step trigger probability (100% / 75% / 50% / 25%)"));
    mProbBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #7fb3d5; border: 1px solid #30363d; border-radius: 3px; font-size: 8px; padding: 0 2px; }");
    connect(mProbBtn, &QPushButton::clicked, this, [this]() {
        if (mUpdatingUi) return;
        if (mState.prob > 0.85f) mState.prob = 0.75f;
        else if (mState.prob > 0.60f) mState.prob = 0.50f;
        else if (mState.prob > 0.35f) mState.prob = 0.25f;
        else mState.prob = 1.0f;
        mProbBtn->setText(QString("%1%").arg(qRound(mState.prob * 100)));
        emitCurrentState();
    });
    modRow->addWidget(mProbBtn, 1);
    lay->addLayout(modRow);

    mCcSlider = new QSlider(Qt::Horizontal);
    mCcSlider->setRange(-1, 127);
    mCcSlider->setValue(-1);
    mCcSlider->setFixedHeight(12);
    mCcSlider->setToolTip(tr("Per-step CC modulation (-1 = off, 0..127 = send CC on step)"));
    connect(mCcSlider, &QSlider::valueChanged, this, [this](int val) {
        if (mUpdatingUi) return;
        mState.ccVal = val;
        mCcLabel->setText(val < 0 ? QStringLiteral("CC:--") : QString("CC:%1").arg(val));
        emitCurrentState();
    });
    lay->addWidget(mCcSlider);

    mCcLabel = new QLabel(QStringLiteral("CC:--"));
    mCcLabel->setAlignment(Qt::AlignCenter);
    mCcLabel->setStyleSheet("QLabel { color: #8b949e; font-size: 8px; border: none; }");
    lay->addWidget(mCcLabel);

    updateStyle();
}

void StepColumnWidget::syncFromState(const StepSeqStepState& st, bool inLength, bool isPlayhead) {
    mUpdatingUi = true;
    mState = st;
    mInLength = inLength;
    mIsPlayhead = isPlayhead;

    mGateBtn->setChecked(st.active);
    mGateBtn->setText(st.active ? tr("ON") : tr("--"));
    mPitchCtrl->setNote(st.note, false);
    mVelSlider->setValue(qBound(1, st.vel, 127));
    mVelLabel->setText(QString("V:%1").arg(st.vel));
    mRatchetBtn->setText(QString("R%1").arg(qBound(1, st.ratchet, 4)));
    mProbBtn->setText(QString("%1%").arg(qRound(st.prob * 100)));
    mCcSlider->setValue(qBound(-1, st.ccVal, 127));
    mCcLabel->setText(st.ccVal < 0 ? QStringLiteral("CC:--") : QString("CC:%1").arg(st.ccVal));

    setEnabled(inLength);
    updateStyle();
    mUpdatingUi = false;
}

void StepColumnWidget::setPlayhead(bool isPlayhead) {
    if (mIsPlayhead == isPlayhead)
        return;
    mIsPlayhead = isPlayhead;
    updateStyle();
}

void StepColumnWidget::updateStyle() {
    const QString border = mIsPlayhead
        ? QStringLiteral("#00d2d3")
        : (mState.active ? QStringLiteral("#e67e22") : QStringLiteral("#30363d"));
    const QString bg = !mInLength
        ? QStringLiteral("#0d1117")
        : (mIsPlayhead ? QStringLiteral("#142634")
                       : (mState.active ? QStringLiteral("#1c1712") : QStringLiteral("#161b22")));
    const int borderPx = mIsPlayhead ? 2 : 1;

    setStyleSheet(QString("StepColumnWidget { background-color: %1; border: %2px solid %3; border-radius: 4px; }")
                      .arg(bg)
                      .arg(borderPx)
                      .arg(border));

    mIndexLabel->setStyleSheet(mIsPlayhead
        ? QStringLiteral("QLabel { background: #00d2d3; color: #0d1117; border-radius: 2px; font-weight: bold; font-size: 9px; }")
        : QStringLiteral("QLabel { color: #8b949e; font-weight: bold; font-size: 9px; border: none; }"));

    mGateBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #6e7681; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; font-weight: bold; }"
        "QPushButton:checked { background: #d35400; color: #ffffff; border-color: #e67e22; }");
}

void StepColumnWidget::emitCurrentState() {
    emit stepEdited(mStepIndex, mState);
}

// ============================================================================
// StepSeqMidiFxInspector
// ============================================================================

StepSeqMidiFxInspector::StepSeqMidiFxInspector(QWidget* parent)
    : QWidget(parent) {
    setMinimumWidth(200);
    QVBoxLayout* root = new QVBoxLayout(this);
    root->setContentsMargins(0, 0, 0, 0);
    root->setSpacing(2);

    mTabs = new QTabWidget;
    mTabs->setStyleSheet(
        "QTabWidget::pane { border: 1px solid #21262d; background: #0d1117; border-radius: 4px; }"
        "QTabBar::tab { background: #161b22; color: #8b949e; padding: 2px 9px; border: 1px solid #21262d; font-size: 9px; }"
        "QTabBar::tab:selected { background: #1f2833; color: #e6edf3; border-bottom-color: #d35400; }");

    QLabel* hdr = new QLabel(tr("MIDI FX Rack"));
    hdr->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; font-weight: bold; padding: 2px 6px; }");
    mTabs->setCornerWidget(hdr, Qt::TopRightCorner);

    auto makeScrollTab = [](const QList<QWidget*>& cards) -> QScrollArea* {
        QScrollArea* sa = new QScrollArea;
        sa->setWidgetResizable(true);
        sa->setFrameShape(QFrame::NoFrame);
        sa->setHorizontalScrollBarPolicy(Qt::ScrollBarAsNeeded);
        sa->setVerticalScrollBarPolicy(Qt::ScrollBarAsNeeded);
        sa->setStyleSheet("QScrollArea { background: transparent; border: none; }");
        QWidget* container = new QWidget;
        container->setStyleSheet("QWidget { background: transparent; }");
        QHBoxLayout* row = new QHBoxLayout(container);
        row->setContentsMargins(3, 3, 3, 3);
        row->setSpacing(4);
        for (QWidget* c : cards)
            row->addWidget(c);
        row->addStretch(1);
        sa->setWidget(container);
        return sa;
    };

    mTabs->addTab(makeScrollTab({ createScaleCard(), createChordCard(), createArpCard() }),
                  tr("Scale / Chord / Arp"));
    mTabs->addTab(makeScrollTab({ createHumanCard(), createEchoCard() }),
                  tr("Humanize / MIDI Echo"));
    for (MixerRotaryKnob* k : mTabs->findChildren<MixerRotaryKnob*>())
        k->setFixedSize(42, 44);
    root->addWidget(mTabs, 1);
}

QWidget* StepSeqMidiFxInspector::createScaleCard() {
    QPushButton* rstBtn = nullptr;
    QGridLayout* grid = nullptr;
    QWidget* card = makeMidiFxCard(tr("Scale Quantize"), QColor(0x4ea8de), mScaleEnableBtn, rstBtn, grid);
    connect(mScaleEnableBtn, &QPushButton::toggled, this, [this](bool on) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("scale"), QStringLiteral("enabled"), on ? 1.0f : 0.0f);
    });
    connect(rstBtn, &QPushButton::clicked, this, [this]() { emit fxResetRequested(QStringLiteral("scale")); });

    QWidget* rootCell = makeComboCell(tr("Root"), mScaleRootCombo,
        { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" });
    connect(mScaleRootCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("scale"), QStringLiteral("root"), static_cast<float>(idx));
    });

    QWidget* typeCell = makeComboCell(tr("Scale"), mScaleTypeCombo,
        { "Chromatic", "Minor", "Major", "Dorian", "Phrygian", "Lydian", "Mixolydian", "Min Pent", "Maj Pent", "Hirajoshi", "WholeTone" });
    connect(mScaleTypeCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("scale"), QStringLiteral("scaleIdx"), static_cast<float>(idx));
    });

    mScaleTransKnob = new MixerRotaryKnob(tr("Trans"), -24.0f, 24.0f, 0.0f, false, QColor(0x4ea8de));
    mScaleTransKnob->setBipolar(true);
    mScaleTransKnob->setFormatter([](float v) {
        int iv = qRound(v);
        return QString("%1%2st").arg(iv > 0 ? "+" : "").arg(iv);
    });
    connect(mScaleTransKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("scale"), QStringLiteral("transpose"), std::round(v));
    });

    mScaleMinKnob = new MixerRotaryKnob(tr("FoldMin"), 12.0f, 96.0f, 36.0f, false, QColor(0x4ea8de));
    mScaleMinKnob->setFormatter([](float v) { return formatMidiNote(qRound(v)); });
    connect(mScaleMinKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("scale"), QStringLiteral("foldMin"), std::round(v));
    });

    mScaleMaxKnob = new MixerRotaryKnob(tr("FoldMax"), 36.0f, 127.0f, 84.0f, false, QColor(0x4ea8de));
    mScaleMaxKnob->setFormatter([](float v) { return formatMidiNote(qRound(v)); });
    connect(mScaleMaxKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("scale"), QStringLiteral("foldMax"), std::round(v));
    });

    grid->addWidget(rootCell, 0, 0);
    grid->addWidget(typeCell, 0, 1, 1, 2);
    grid->addWidget(mScaleTransKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mScaleMinKnob, 1, 1, Qt::AlignCenter);
    grid->addWidget(mScaleMaxKnob, 1, 2, Qt::AlignCenter);
    return card;
}

QWidget* StepSeqMidiFxInspector::createChordCard() {
    QPushButton* rstBtn = nullptr;
    QGridLayout* grid = nullptr;
    QWidget* card = makeMidiFxCard(tr("Chord Gen"), QColor(0xf39c12), mChordEnableBtn, rstBtn, grid);
    connect(mChordEnableBtn, &QPushButton::toggled, this, [this](bool on) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("chord"), QStringLiteral("enabled"), on ? 1.0f : 0.0f);
    });
    connect(rstBtn, &QPushButton::clicked, this, [this]() { emit fxResetRequested(QStringLiteral("chord")); });

    QWidget* voicingCell = makeComboCell(tr("Voicing"), mChordVoicingCombo, {});
    mChordVoicingCombo->addItem(tr("Octave"), 0);
    mChordVoicingCombo->addItem(tr("5th (Power)"), 1);
    mChordVoicingCombo->addItem(tr("Maj Triad"), 2);
    mChordVoicingCombo->addItem(tr("Min Triad"), 7);
    mChordVoicingCombo->addItem(tr("Dim Triad"), 8);
    mChordVoicingCombo->addItem(tr("Aug Triad"), 9);
    mChordVoicingCombo->addItem(tr("Scale Triad"), 12);
    mChordVoicingCombo->addItem(tr("Maj7"), 3);
    mChordVoicingCombo->addItem(tr("Min7"), 10);
    mChordVoicingCombo->addItem(tr("Dom7"), 11);
    mChordVoicingCombo->addItem(tr("Maj9"), 4);
    mChordVoicingCombo->addItem(tr("Sus4"), 5);
    mChordVoicingCombo->addItem(tr("Cluster"), 6);
    connect(mChordVoicingCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        if (!mUpdatingUi) {
            emit fxParamChanged(QStringLiteral("chord"), QStringLiteral("voicing"),
                                static_cast<float>(mChordVoicingCombo->currentData().toInt()));
        }
    });

    mChordInvKnob = new MixerRotaryKnob(tr("Invert"), -2.0f, 2.0f, 0.0f, false, QColor(0xf39c12));
    mChordInvKnob->setBipolar(true);
    mChordInvKnob->setFormatter([](float v) { return QString::number(qRound(v)); });
    connect(mChordInvKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("chord"), QStringLiteral("inversion"), std::round(v));
    });

    mChordStrumKnob = new MixerRotaryKnob(tr("Strum"), 0.0f, 80.0f, 12.0f, false, QColor(0xf39c12));
    mChordStrumKnob->setFormatter([](float v) { return QString("%1ms").arg(qRound(v)); });
    connect(mChordStrumKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("chord"), QStringLiteral("strumMs"), v);
    });

    mChordVelDecayKnob = new MixerRotaryKnob(tr("Decay"), 0.50f, 1.0f, 0.85f, false, QColor(0xf39c12));
    mChordVelDecayKnob->setFormatter([](float v) { return QString("%1%").arg(qRound(v * 100)); });
    connect(mChordVelDecayKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("chord"), QStringLiteral("velDecay"), v);
    });

    grid->addWidget(voicingCell, 0, 0, 1, 2);
    grid->addWidget(mChordInvKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mChordStrumKnob, 1, 1, Qt::AlignCenter);
    grid->addWidget(mChordVelDecayKnob, 1, 2, Qt::AlignCenter);
    return card;
}

QWidget* StepSeqMidiFxInspector::createArpCard() {
    QPushButton* rstBtn = nullptr;
    QGridLayout* grid = nullptr;
    QWidget* card = makeMidiFxCard(tr("Arpeggiator"), QColor(0x2ecc71), mArpEnableBtn, rstBtn, grid);
    connect(mArpEnableBtn, &QPushButton::toggled, this, [this](bool on) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("arp"), QStringLiteral("enabled"), on ? 1.0f : 0.0f);
    });
    connect(rstBtn, &QPushButton::clicked, this, [this]() { emit fxResetRequested(QStringLiteral("arp")); });

    QWidget* modeCell = makeComboCell(tr("Mode"), mArpModeCombo,
        { "Up", "Down", "Up/Dn", "Random", "Order" });
    connect(mArpModeCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("arp"), QStringLiteral("mode"), static_cast<float>(idx));
    });

    mArpOctKnob = new MixerRotaryKnob(tr("Octs"), 1.0f, 4.0f, 2.0f, false, QColor(0x2ecc71));
    mArpOctKnob->setFormatter([](float v) { return QString("%1 oct").arg(qRound(v)); });
    connect(mArpOctKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("arp"), QStringLiteral("octaves"), std::round(v));
    });

    mArpRateKnob = new MixerRotaryKnob(tr("Rate"), 1.0f, 4.0f, 2.0f, false, QColor(0x2ecc71));
    mArpRateKnob->setFormatter([](float v) { return QString("%1x").arg(qRound(v)); });
    connect(mArpRateKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("arp"), QStringLiteral("rateMult"), std::round(v));
    });

    mArpGateKnob = new MixerRotaryKnob(tr("Gate"), 0.15f, 1.0f, 0.70f, false, QColor(0x2ecc71));
    mArpGateKnob->setFormatter([](float v) { return QString("%1%").arg(qRound(v * 100)); });
    connect(mArpGateKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("arp"), QStringLiteral("gate"), v);
    });

    grid->addWidget(modeCell, 0, 0, 1, 2);
    grid->addWidget(mArpOctKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mArpRateKnob, 1, 1, Qt::AlignCenter);
    grid->addWidget(mArpGateKnob, 1, 2, Qt::AlignCenter);
    return card;
}

QWidget* StepSeqMidiFxInspector::createHumanCard() {
    QPushButton* rstBtn = nullptr;
    QGridLayout* grid = nullptr;
    QWidget* card = makeMidiFxCard(tr("Humanizer"), QColor(0x9b59b6), mHumanEnableBtn, rstBtn, grid);
    connect(mHumanEnableBtn, &QPushButton::toggled, this, [this](bool on) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("human"), QStringLiteral("enabled"), on ? 1.0f : 0.0f);
    });
    connect(rstBtn, &QPushButton::clicked, this, [this]() { emit fxResetRequested(QStringLiteral("human")); });

    mHumanJitterKnob = new MixerRotaryKnob(tr("Jitter"), 0.0f, 40.0f, 8.0f, false, QColor(0x9b59b6));
    mHumanJitterKnob->setFormatter([](float v) { return QString("%1ms").arg(qRound(v)); });
    connect(mHumanJitterKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("human"), QStringLiteral("timeJitterMs"), v);
    });

    mHumanVelRandKnob = new MixerRotaryKnob(tr("VelRnd"), 0.0f, 40.0f, 14.0f, false, QColor(0x9b59b6));
    mHumanVelRandKnob->setFormatter([](float v) { return QString("+-%1").arg(qRound(v)); });
    connect(mHumanVelRandKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("human"), QStringLiteral("velRand"), v);
    });

    mHumanAccentKnob = new MixerRotaryKnob(tr("Accent"), 0.0f, 1.0f, 0.35f, false, QColor(0x9b59b6));
    mHumanAccentKnob->setFormatter([](float v) { return QString("%1%").arg(qRound(v * 100)); });
    connect(mHumanAccentKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("human"), QStringLiteral("accent"), v);
    });

    mHumanProbKnob = new MixerRotaryKnob(tr("Prob"), 0.0f, 1.0f, 1.0f, false, QColor(0x9b59b6));
    mHumanProbKnob->setFormatter([](float v) { return QString("%1%").arg(qRound(v * 100)); });
    connect(mHumanProbKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("human"), QStringLiteral("prob"), v);
    });

    grid->addWidget(mHumanJitterKnob, 0, 0, Qt::AlignCenter);
    grid->addWidget(mHumanVelRandKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mHumanAccentKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mHumanProbKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* StepSeqMidiFxInspector::createEchoCard() {
    QPushButton* rstBtn = nullptr;
    QGridLayout* grid = nullptr;
    QWidget* card = makeMidiFxCard(tr("MIDI Echo"), QColor(0x00d2d3), mEchoEnableBtn, rstBtn, grid);
    connect(mEchoEnableBtn, &QPushButton::toggled, this, [this](bool on) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("echo"), QStringLiteral("enabled"), on ? 1.0f : 0.0f);
    });
    connect(rstBtn, &QPushButton::clicked, this, [this]() { emit fxResetRequested(QStringLiteral("echo")); });

    mEchoRepeatsKnob = new MixerRotaryKnob(tr("Repeats"), 1.0f, 6.0f, 3.0f, false, QColor(0x00d2d3));
    mEchoRepeatsKnob->setFormatter([](float v) { return QString("%1x").arg(qRound(v)); });
    connect(mEchoRepeatsKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("echo"), QStringLiteral("repeats"), std::round(v));
    });

    mEchoDelayKnob = new MixerRotaryKnob(tr("Delay"), 40.0f, 600.0f, 180.0f, true, QColor(0x00d2d3));
    mEchoDelayKnob->setFormatter([](float v) { return QString("%1ms").arg(qRound(v)); });
    connect(mEchoDelayKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("echo"), QStringLiteral("delayMs"), v);
    });

    mEchoDecayKnob = new MixerRotaryKnob(tr("VelDec"), 0.30f, 0.95f, 0.65f, false, QColor(0x00d2d3));
    mEchoDecayKnob->setFormatter([](float v) { return QString("%1%").arg(qRound(v * 100)); });
    connect(mEchoDecayKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("echo"), QStringLiteral("velDecay"), v);
    });

    mEchoPitchKnob = new MixerRotaryKnob(tr("Pitch"), -12.0f, 12.0f, 7.0f, false, QColor(0x00d2d3));
    mEchoPitchKnob->setBipolar(true);
    mEchoPitchKnob->setFormatter([](float v) {
        int iv = qRound(v);
        return QString("%1%2st").arg(iv > 0 ? "+" : "").arg(iv);
    });
    connect(mEchoPitchKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi) emit fxParamChanged(QStringLiteral("echo"), QStringLiteral("pitchShift"), std::round(v));
    });

    grid->addWidget(mEchoRepeatsKnob, 0, 0, Qt::AlignCenter);
    grid->addWidget(mEchoDelayKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mEchoDecayKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mEchoPitchKnob, 1, 1, Qt::AlignCenter);
    return card;
}

void StepSeqMidiFxInspector::syncFromState(const StepSeqMidiFxState& fx) {
    mUpdatingUi = true;

    mScaleEnableBtn->setChecked(fx.scaleEnabled);
    mScaleRootCombo->setCurrentIndex(qBound(0, fx.scaleRoot, 11));
    mScaleTypeCombo->setCurrentIndex(qBound(0, fx.scaleIdx, 10));
    mScaleTransKnob->setValue(static_cast<float>(fx.scaleTranspose), false);
    mScaleMinKnob->setValue(static_cast<float>(fx.scaleFoldMin), false);
    mScaleMaxKnob->setValue(static_cast<float>(fx.scaleFoldMax), false);

    mChordEnableBtn->setChecked(fx.chordEnabled);
    {
        int vIdx = mChordVoicingCombo->findData(fx.chordVoicing);
        mChordVoicingCombo->setCurrentIndex(vIdx >= 0 ? vIdx : 2);
    }
    mChordInvKnob->setValue(static_cast<float>(fx.chordInversion), false);
    mChordStrumKnob->setValue(fx.chordStrumMs, false);
    mChordVelDecayKnob->setValue(fx.chordVelDecay, false);

    mArpEnableBtn->setChecked(fx.arpEnabled);
    mArpModeCombo->setCurrentIndex(qBound(0, fx.arpMode, 4));
    mArpOctKnob->setValue(static_cast<float>(fx.arpOctaves), false);
    mArpRateKnob->setValue(static_cast<float>(fx.arpRateMult), false);
    mArpGateKnob->setValue(fx.arpGate, false);

    mHumanEnableBtn->setChecked(fx.humanEnabled);
    mHumanJitterKnob->setValue(fx.humanJitterMs, false);
    mHumanVelRandKnob->setValue(fx.humanVelRand, false);
    mHumanAccentKnob->setValue(fx.humanAccent, false);
    mHumanProbKnob->setValue(fx.humanProb, false);

    mEchoEnableBtn->setChecked(fx.echoEnabled);
    mEchoRepeatsKnob->setValue(static_cast<float>(fx.echoRepeats), false);
    mEchoDelayKnob->setValue(fx.echoDelayMs, false);
    mEchoDecayKnob->setValue(fx.echoVelDecay, false);
    mEchoPitchKnob->setValue(static_cast<float>(fx.echoPitchShift), false);

    mUpdatingUi = false;
}

// ============================================================================
// StepSeqWidget
// ============================================================================

StepSeqWidget::StepSeqWidget(ScProcess* scLang, ScServer* scServer, QWidget* parent)
    : QWidget(parent), mLang(scLang), mServer(scServer) {
    setStyleSheet("StepSeqWidget { background-color: #0d1117; }");

    mOscSocket = new QUdpSocket(this);
    if (mOscSocket->bind(QHostAddress::LocalHost, 0)) {
        mOscPort = mOscSocket->localPort();
    }
    connect(mOscSocket, &QUdpSocket::readyRead, this, &StepSeqWidget::onOscDatagrams);

    QVBoxLayout* root = new QVBoxLayout(this);
    root->setContentsMargins(4, 2, 4, 3);
    root->setSpacing(3);

    // --- Row 0: Parallel Per-Synth Sequencer Tab Bar (one independent sequencer per Design synth) ---
    mSynthTabsWidget = new QWidget;
    mSynthTabsWidget->setVisible(false);
    mSynthTabsLayout = new QHBoxLayout(mSynthTabsWidget);
    mSynthTabsLayout->setContentsMargins(2, 0, 2, 1);
    mSynthTabsLayout->setSpacing(5);
    mSynthTabsLayout->addStretch(1);
    root->addWidget(mSynthTabsWidget);

    // --- Row 1: Header & Transport Bar (responsive FlowLayout) ---
    QWidget* hdrBar = new QWidget;
    FlowLayout* hdr = new FlowLayout(hdrBar, 0, 5, 3);
    hdr->setContentsMargins(2, 0, 2, 0);

    QLabel* title = new QLabel(tr("Design Step Sequencer"));
    title->setStyleSheet("QLabel { color: #e6edf3; font-size: 11px; font-weight: bold; }");
    hdr->addWidget(title);

    mDesignBadgeLabel = new QLabel(tr("No Design Synth"));
    mDesignBadgeLabel->setStyleSheet(
        "QLabel { background: #1f2833; color: #8b949e; padding: 1px 7px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    hdr->addWidget(mDesignBadgeLabel);

    mPlayBtn = new QPushButton(tr("Play"));
    mPlayBtn->setCheckable(true);
    mPlayBtn->setFixedHeight(21);
    mPlayBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 10px; }"
        "QPushButton:checked { background: #145a32; color: #2ecc71; border-color: #2ecc71; }");
    connect(mPlayBtn, &QPushButton::clicked, this, [this](bool on) {
        QJsonObject extra;
        extra["bpm"] = mState.bpm;
        extra["div_idx"] = mState.divIdx;
        extra["num_steps"] = mState.numSteps;
        extra["design_label"] = mState.designLabel;
        recordTraceEvent(on ? QStringLiteral("step_seq_play") : QStringLiteral("step_seq_stop"),
                         on ? QString("Started @ %1 BPM (%2)").arg(mState.bpm, 0, 'f', 0).arg(mState.designLabel)
                            : QStringLiteral("Stopped playback (All Notes Off)"),
                         extra, true);
        sendLangRequest(QStringLiteral("stepSeqSetPlaying"), on ? QStringLiteral("1") : QStringLiteral("0"));
    });
    hdr->addWidget(mPlayBtn);

    mPanicBtn = new QPushButton(tr("Panic"));
    mPanicBtn->setFixedHeight(21);
    mPanicBtn->setToolTip(tr("Send All Notes Off to active Design synthesizer"));
    mPanicBtn->setStyleSheet(
        "QPushButton { background: #3b1c1c; color: #f1948a; border: 1px solid #922b21; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
        "QPushButton:hover { background: #922b21; color: #ffffff; }");
    connect(mPanicBtn, &QPushButton::clicked, this, [this]() {
        recordTraceEvent(QStringLiteral("step_seq_panic"), QStringLiteral("Manual Panic / All Notes Off sent"), QJsonObject(), true);
        sendLangRequest(QStringLiteral("stepSeqPanic"));
    });
    hdr->addWidget(mPanicBtn);

    QWidget* bpmBox = new QWidget;
    QHBoxLayout* bpmLay = new QHBoxLayout(bpmBox);
    bpmLay->setContentsMargins(0, 0, 0, 0);
    bpmLay->setSpacing(3);
    QLabel* bpmLbl = new QLabel(tr("BPM:"));
    bpmLbl->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; }");
    bpmLay->addWidget(bpmLbl);
    mBpmSpin = new QSpinBox;
    mBpmSpin->setRange(40, 240);
    mBpmSpin->setValue(120);
    mBpmSpin->setFixedSize(48, 20);
    mBpmSpin->setStyleSheet("QSpinBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mBpmSpin, QOverload<int>::of(&QSpinBox::valueChanged), this, [this](int val) {
        if (mUpdatingUi) return;
        mState.bpm = static_cast<float>(val);
        sendTransportToLang();
    });
    bpmLay->addWidget(mBpmSpin);
    hdr->addWidget(bpmBox);

    mDivCombo = new QComboBox;
    mDivCombo->addItems({ "1/4", "1/8", "1/16", "1/8T", "1/16T", "1/32" });
    mDivCombo->setCurrentIndex(2);
    mDivCombo->setFixedHeight(20);
    mDivCombo->setStyleSheet("QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mDivCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (mUpdatingUi) return;
        mState.divIdx = idx;
        sendTransportToLang();
    });
    hdr->addWidget(mDivCombo);

    QWidget* stepsBox = new QWidget;
    QHBoxLayout* stepsLay = new QHBoxLayout(stepsBox);
    stepsLay->setContentsMargins(0, 0, 0, 0);
    stepsLay->setSpacing(2);

    mStepRemoveBtn = new QPushButton(QStringLiteral("-"));
    mStepRemoveBtn->setFixedSize(20, 20);
    mStepRemoveBtn->setToolTip(tr("Remove 1 step from sequence (min 1)"));
    mStepRemoveBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 11px; font-weight: bold; }"
        "QPushButton:hover { border-color: #58a6ff; }"
        "QPushButton:disabled { color: #484f58; }");
    connect(mStepRemoveBtn, &QPushButton::clicked, this, [this]() {
        if (mState.numSteps <= 1) return;
        --mState.numSteps;
        sendTransportToLang();
        refreshUiFromState();
    });
    stepsLay->addWidget(mStepRemoveBtn);

    mStepsLabel = new QLabel(tr("4 stp"));
    mStepsLabel->setAlignment(Qt::AlignCenter);
    mStepsLabel->setFixedHeight(20);
    mStepsLabel->setMinimumWidth(36);
    mStepsLabel->setToolTip(tr("Active sequence length (1..16 steps)"));
    mStepsLabel->setStyleSheet(
        "QLabel { background: #161b22; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 5px; }");
    stepsLay->addWidget(mStepsLabel);

    mStepAddBtn = new QPushButton(QStringLiteral("+"));
    mStepAddBtn->setFixedSize(20, 20);
    mStepAddBtn->setToolTip(tr("Add 1 step to sequence (max 16)"));
    mStepAddBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 11px; font-weight: bold; }"
        "QPushButton:hover { border-color: #58a6ff; }"
        "QPushButton:disabled { color: #484f58; }");
    connect(mStepAddBtn, &QPushButton::clicked, this, [this]() {
        if (mState.numSteps >= 16) return;
        ++mState.numSteps;
        sendTransportToLang();
        refreshUiFromState();
    });
    stepsLay->addWidget(mStepAddBtn);
    hdr->addWidget(stepsBox);

    mDirCombo = new QComboBox;
    mDirCombo->addItems({ "Fwd", "Rev", "PingPong", "Random", "Euclid" });
    mDirCombo->setFixedHeight(20);
    mDirCombo->setStyleSheet("QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mDirCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (mUpdatingUi) return;
        mState.dirMode = idx;
        sendTransportToLang();
    });
    hdr->addWidget(mDirCombo);

    mOctaveCombo = new QComboBox;
    for (int o = -3; o <= 3; ++o)
        mOctaveCombo->addItem(QString("Oct %1%2").arg(o > 0 ? "+" : "").arg(o), o);
    mOctaveCombo->setCurrentIndex(3); // 0
    mOctaveCombo->setFixedHeight(20);
    mOctaveCombo->setStyleSheet("QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mOctaveCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        if (mUpdatingUi) return;
        mState.octaveShift = mOctaveCombo->currentData().toInt();
        sendTransportToLang();
    });
    hdr->addWidget(mOctaveCombo);

    QWidget* swingBox = new QWidget;
    QHBoxLayout* swingLay = new QHBoxLayout(swingBox);
    swingLay->setContentsMargins(0, 0, 0, 0);
    swingLay->setSpacing(3);
    QLabel* swingLbl = new QLabel(tr("Swg:"));
    swingLbl->setStyleSheet("QLabel { color: #d35400; font-size: 9px; font-weight: bold; }");
    swingLay->addWidget(swingLbl);
    mSwingSpin = new QSpinBox;
    mSwingSpin->setRange(0, 75);
    mSwingSpin->setValue(0);
    mSwingSpin->setSuffix(QStringLiteral("%"));
    mSwingSpin->setFixedSize(48, 20);
    mSwingSpin->setToolTip(tr("Step swing percentage (0%..75%)"));
    mSwingSpin->setStyleSheet("QSpinBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mSwingSpin, QOverload<int>::of(&QSpinBox::valueChanged), this, [this](int val) {
        if (mUpdatingUi) return;
        mState.swing = static_cast<float>(val) / 100.0f;
        sendTransportToLang();
    });
    swingLay->addWidget(mSwingSpin);
    hdr->addWidget(swingBox);

    QWidget* gateBox = new QWidget;
    QHBoxLayout* gateLay = new QHBoxLayout(gateBox);
    gateLay->setContentsMargins(0, 0, 0, 0);
    gateLay->setSpacing(3);
    QLabel* gateLbl = new QLabel(tr("Gate:"));
    gateLbl->setStyleSheet("QLabel { color: #00d2d3; font-size: 9px; font-weight: bold; }");
    gateLay->addWidget(gateLbl);
    mGateSpin = new QSpinBox;
    mGateSpin->setRange(10, 150);
    mGateSpin->setValue(75);
    mGateSpin->setSuffix(QStringLiteral("%"));
    mGateSpin->setFixedSize(52, 20);
    mGateSpin->setToolTip(tr("Global step gate length percentage (10%..150%)"));
    mGateSpin->setStyleSheet("QSpinBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mGateSpin, QOverload<int>::of(&QSpinBox::valueChanged), this, [this](int val) {
        if (mUpdatingUi) return;
        mState.gateScale = static_cast<float>(val) / 100.0f;
        sendTransportToLang();
    });
    gateLay->addWidget(mGateSpin);
    hdr->addWidget(gateBox);

    mSyncBtn = new QPushButton(tr("Sync"));
    mSyncBtn->setFixedHeight(20);
    mSyncBtn->setStyleSheet("QPushButton { background: #21262d; color: #7fb3d5; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 7px; }");
    connect(mSyncBtn, &QPushButton::clicked, this, [this]() {
        sendLangRequest(QStringLiteral("stepSeqSyncNow"));
    });
    hdr->addWidget(mSyncBtn);

    mFxToggleBtn = new QPushButton(tr("MIDI FX"));
    mFxToggleBtn->setCheckable(true);
    mFxToggleBtn->setChecked(true);
    mFxToggleBtn->setFixedHeight(20);
    mFxToggleBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 8px; }"
        "QPushButton:checked { background: #1f618d; color: #ebf5fb; border-color: #5dade2; }");
    hdr->addWidget(mFxToggleBtn);
    root->addWidget(hdrBar);

    // --- Row 2: Adaptive Design Context & MIDI Controller Bar (responsive FlowLayout) ---
    QWidget* adaptWidget = new QWidget;
    FlowLayout* adaptBar = new FlowLayout(adaptWidget, 0, 6, 3);
    adaptBar->setContentsMargins(2, 0, 2, 0);

    mZonesLabel = new QLabel(tr("Zones: waiting for Design synth"));
    mZonesLabel->setMaximumWidth(220);
    mZonesLabel->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; }");
    adaptBar->addWidget(mZonesLabel);

    QWidget* ccBox = new QWidget;
    QHBoxLayout* ccLay = new QHBoxLayout(ccBox);
    ccLay->setContentsMargins(0, 0, 0, 0);
    ccLay->setSpacing(4);
    QLabel* ccLbl = new QLabel(tr("CC Lane:"));
    ccLbl->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; }");
    ccLay->addWidget(ccLbl);

    mCcTargetCombo = new QComboBox;
    mCcTargetCombo->setMinimumWidth(85);
    mCcTargetCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mCcTargetCombo->setMinimumContentsLength(8);
    mCcTargetCombo->setFixedHeight(20);
    mCcTargetCombo->setStyleSheet("QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    connect(mCcTargetCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        if (mUpdatingUi || mCcTargetCombo->count() == 0) return;
        mState.targetCcNum = mCcTargetCombo->currentData().toInt();
        sendTransportToLang();
    });
    ccLay->addWidget(mCcTargetCombo);
    adaptBar->addWidget(ccBox);

    mAdaptBtn = new QPushButton(tr("Adapt to Synth"));
    mAdaptBtn->setFixedHeight(20);
    mAdaptBtn->setToolTip(tr("Calibrate step range & primary CC target to the active Design synthesizer zones"));
    mAdaptBtn->setStyleSheet(
        "QPushButton { background: #6e2c00; color: #f8c471; border: 1px solid #d35400; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 8px; }"
        "QPushButton:hover { background: #935116; }");
    connect(mAdaptBtn, &QPushButton::clicked, this, [this]() {
        recordTraceEvent(QStringLiteral("step_seq_adapt"), QString("Calibrating sequencer to Design synth '%1'").arg(mState.designLabel), QJsonObject(), true);
        sendLangRequest(QStringLiteral("stepSeqAdaptToDesign"));
    });
    adaptBar->addWidget(mAdaptBtn);

    QWidget* presetBox = new QWidget;
    QHBoxLayout* presetLay = new QHBoxLayout(presetBox);
    presetLay->setContentsMargins(0, 0, 0, 0);
    presetLay->setSpacing(4);
    mPresetCombo = new QComboBox;
    mPresetCombo->addItem(tr("Euclidean"), QStringLiteral("euclidean"));
    mPresetCombo->addItem(tr("Acid Bass"), QStringLiteral("bass"));
    mPresetCombo->addItem(tr("Arp Flow"), QStringLiteral("arp"));
    mPresetCombo->addItem(tr("Ambient"), QStringLiteral("ambient"));
    mPresetCombo->addItem(tr("Mutate"), QStringLiteral("mutate"));
    mPresetCombo->addItem(tr("Clear"), QStringLiteral("clear"));
    mPresetCombo->setFixedHeight(20);
    mPresetCombo->setStyleSheet("QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    presetLay->addWidget(mPresetCombo);

    mApplyPresetBtn = new QPushButton(tr("Fill"));
    mApplyPresetBtn->setFixedHeight(20);
    mApplyPresetBtn->setToolTip(tr("Fill all 16 steps using the selected pattern preset"));
    mApplyPresetBtn->setStyleSheet("QPushButton { background: #21262d; color: #d0d7de; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 7px; }");
    connect(mApplyPresetBtn, &QPushButton::clicked, this, [this]() {
        const QString pName = mPresetCombo->currentData().toString();
        QJsonObject extra;
        extra["preset"] = pName;
        recordTraceEvent(QStringLiteral("step_seq_preset"), QString("Applied pattern preset: %1").arg(pName), extra, true);
        sendLangRequest(QStringLiteral("stepSeqPreset"), pName);
    });
    presetLay->addWidget(mApplyPresetBtn);

    mRandomizeBtn = new QPushButton(tr("Randomize"));
    mRandomizeBtn->setFixedHeight(20);
    mRandomizeBtn->setToolTip(tr("Randomize all steps across gates, notes, velocity, gate length, probability, ratchets, and CC values"));
    mRandomizeBtn->setStyleSheet(
        "QPushButton { background: #1f2937; color: #93c5fd; border: 1px solid #3b82f6; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
        "QPushButton:hover { background: #1e3a8a; }");
    connect(mRandomizeBtn, &QPushButton::clicked, this, [this]() {
        QJsonObject extra;
        extra["preset"] = QStringLiteral("randomize");
        recordTraceEvent(QStringLiteral("step_seq_preset"), QStringLiteral("Randomized all step parameters"), extra, true);
        sendLangRequest(QStringLiteral("stepSeqPreset"), QStringLiteral("randomize"));
    });
    presetLay->addWidget(mRandomizeBtn);
    adaptBar->addWidget(presetBox);

    QWidget* midiBox = new QWidget;
    QHBoxLayout* midiLay = new QHBoxLayout(midiBox);
    midiLay->setContentsMargins(0, 0, 0, 0);
    midiLay->setSpacing(4);
    QLabel* midiLbl = new QLabel(tr("Design MIDI:"));
    midiLbl->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; }");
    midiLay->addWidget(midiLbl);

    mMidiCtrlCombo = new QComboBox;
    mMidiCtrlCombo->setMinimumWidth(165);
    mMidiCtrlCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mMidiCtrlCombo->setMinimumContentsLength(12);
    mMidiCtrlCombo->setFixedHeight(20);
    mMidiCtrlCombo->setToolTip(tr("MIDI controller routed to generated Design synthesizers"));
    mMidiCtrlCombo->setStyleSheet("QComboBox { background: #21262d; color: #e6edf3; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; }");
    mMidiCtrlCombo->addItem(tr("Auto (loopMIDI / BeatStep / HW)"), QStringLiteral("auto"));
    mMidiCtrlCombo->addItem(tr("All MIDI Controllers (Omni)"), QStringLiteral("omni"));
    connect(mMidiCtrlCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        if (mUpdatingUi) return;
        const QString spec = mMidiCtrlCombo->currentData().toString();
        emit midiControllerSelected(spec);
    });
    midiLay->addWidget(mMidiCtrlCombo);

    mMidiRefreshBtn = new QPushButton(QStringLiteral("\xE2\x86\xBB")); // ↻
    mMidiRefreshBtn->setFixedSize(22, 20);
    mMidiRefreshBtn->setToolTip(tr("Refresh MIDI input controllers"));
    mMidiRefreshBtn->setStyleSheet("QPushButton { background: #21262d; color: #7fb3d5; border: 1px solid #30363d; border-radius: 3px; font-size: 11px; }");
    connect(mMidiRefreshBtn, &QPushButton::clicked, this, [this]() {
        emit refreshMidiControllersRequested();
    });
    midiLay->addWidget(mMidiRefreshBtn);
    adaptBar->addWidget(midiBox);

    root->addWidget(adaptWidget);

    // --- Row 3: Main Splitter (Step Grid | MIDI FX Inspector) ---
    mSplitter = new QSplitter(Qt::Horizontal);
    mSplitter->setHandleWidth(5);
    mSplitter->setChildrenCollapsible(false);
    mSplitter->setStyleSheet("QSplitter::handle { background: #21262d; }");

    mGridScroll = new QScrollArea;
    mGridScroll->setMinimumWidth(180);
    mGridScroll->setWidgetResizable(true);
    mGridScroll->setVerticalScrollBarPolicy(Qt::ScrollBarAsNeeded);
    mGridScroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAsNeeded);
    mGridScroll->setStyleSheet("QScrollArea { background: #0d1117; border: 1px solid #21262d; border-radius: 4px; }");

    mGridContainer = new QWidget;
    mGridContainer->setStyleSheet("QWidget { background: #0d1117; }");
    QVBoxLayout* gridOuter = new QVBoxLayout(mGridContainer);
    gridOuter->setContentsMargins(4, 3, 4, 3);
    gridOuter->setSpacing(2);

    mNoDesignHintLabel = new QLabel(tr(
        "Waiting for an active Design synth (from Design tab, X-Append, or evaluated code) to enable playback & adaptive zone calibration."));
    mNoDesignHintLabel->setWordWrap(true);
    mNoDesignHintLabel->setStyleSheet("QLabel { color: #f39c12; font-size: 9px; padding: 0px 2px; }");
    gridOuter->addWidget(mNoDesignHintLabel);

    QHBoxLayout* colsRow = new QHBoxLayout;
    colsRow->setSpacing(3);
    for (int i = 0; i < 16; ++i) {
        mStepCols[i] = new StepColumnWidget(i, mGridContainer);
        connect(mStepCols[i], &StepColumnWidget::stepEdited, this, [this](int idx, const StepSeqStepState& st) {
            if (idx >= 0 && idx < 16) {
                mState.steps[idx] = st;
                sendStepToLang(idx, st);
            }
        });
        colsRow->addWidget(mStepCols[i]);
    }
    colsRow->addStretch(1);
    gridOuter->addLayout(colsRow, 1);

    mGridScroll->setWidget(mGridContainer);
    mSplitter->addWidget(mGridScroll);

    mFxInspector = new StepSeqMidiFxInspector;
    connect(mFxToggleBtn, &QPushButton::toggled, mFxInspector, &QWidget::setVisible);
    connect(mFxInspector, &StepSeqMidiFxInspector::fxParamChanged, this, [this](const QString& slot, const QString& param, float val) {
        QJsonObject extra;
        extra["slot"] = slot;
        extra["param"] = param;
        extra["value"] = val;
        recordTraceEvent(QStringLiteral("step_seq_fx_change"),
                         QString("FX %1.%2 = %3").arg(slot, param).arg(val, 0, 'f', 2),
                         extra, param == QStringLiteral("enabled"));
        sendLangRequest(QStringLiteral("stepSeqSetFx"), QString("%1|%2|%3").arg(slot, param).arg(val, 0, 'f', 4));
    });
    connect(mFxInspector, &StepSeqMidiFxInspector::fxResetRequested, this, [this](const QString& slot) {
        if (slot == QStringLiteral("scale")) {
            mState.fx.scaleEnabled = true; mState.fx.scaleRoot = 0; mState.fx.scaleIdx = 1;
            mState.fx.scaleTranspose = 0; mState.fx.scaleFoldMin = 36; mState.fx.scaleFoldMax = 84;
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("scale|enabled|1"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("scale|root|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("scale|scaleIdx|1"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("scale|transpose|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("scale|foldMin|36"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("scale|foldMax|84"));
        } else if (slot == QStringLiteral("chord")) {
            mState.fx.chordEnabled = false; mState.fx.chordVoicing = 2; mState.fx.chordInversion = 0;
            mState.fx.chordStrumMs = 12.0f; mState.fx.chordVelDecay = 0.85f;
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("chord|enabled|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("chord|voicing|2"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("chord|inversion|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("chord|strumMs|12"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("chord|velDecay|0.85"));
        } else if (slot == QStringLiteral("arp")) {
            mState.fx.arpEnabled = false; mState.fx.arpMode = 0; mState.fx.arpOctaves = 2;
            mState.fx.arpRateMult = 2; mState.fx.arpGate = 0.70f;
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("arp|enabled|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("arp|mode|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("arp|octaves|2"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("arp|rateMult|2"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("arp|gate|0.70"));
        } else if (slot == QStringLiteral("human")) {
            mState.fx.humanEnabled = false; mState.fx.humanJitterMs = 8.0f; mState.fx.humanVelRand = 14.0f;
            mState.fx.humanAccent = 0.35f; mState.fx.humanProb = 1.0f;
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("human|enabled|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("human|timeJitterMs|8"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("human|velRand|14"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("human|accent|0.35"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("human|prob|1.0"));
        } else if (slot == QStringLiteral("echo")) {
            mState.fx.echoEnabled = false; mState.fx.echoRepeats = 3; mState.fx.echoDelayMs = 180.0f;
            mState.fx.echoVelDecay = 0.65f; mState.fx.echoPitchShift = 7;
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("echo|enabled|0"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("echo|repeats|3"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("echo|delayMs|180"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("echo|velDecay|0.65"));
            sendLangRequest(QStringLiteral("stepSeqSetFx"), QStringLiteral("echo|pitchShift|7"));
        }
        mFxInspector->syncFromState(mState.fx);
    });

    mSplitter->addWidget(mFxInspector);
    mSplitter->setStretchFactor(0, 1);
    mSplitter->setStretchFactor(1, 1);
    mSplitter->setSizes({ 580, 620 });
    root->addWidget(mSplitter, 1);

    // --- Row 4: Live Observability & Traceability Strip (wrapping FlowLayout) ---
    QWidget* telemWidget = new QWidget;
    FlowLayout* telemBar = new FlowLayout(telemWidget, 0, 8, 2);
    telemBar->setContentsMargins(2, 0, 2, 0);

    mBoundMidiLabel = new QLabel(tr("Bound MIDI: Pending"));
    mBoundMidiLabel->setMaximumWidth(210);
    mBoundMidiLabel->setStyleSheet("QLabel { color: #7fb3d5; font-size: 9px; font-family: 'Consolas', monospace; }");
    telemBar->addWidget(mBoundMidiLabel);

    mCountersLabel = new QLabel(tr("Voices: 0 | Notes: 0 | CC: 0"));
    mCountersLabel->setStyleSheet("QLabel { color: #aeb6bf; font-size: 9px; font-family: 'Consolas', monospace; }");
    telemBar->addWidget(mCountersLabel);

    mLastTransformLabel = new QLabel(tr("Transform: —"));
    mLastTransformLabel->setMaximumWidth(210);
    mLastTransformLabel->setStyleSheet("QLabel { color: #58d68d; font-size: 9px; font-family: 'Consolas', monospace; }");
    telemBar->addWidget(mLastTransformLabel);

    mTraceToggleBtn = new QPushButton(tr("Trace Console"));
    mTraceToggleBtn->setCheckable(true);
    mTraceToggleBtn->setChecked(false);
    mTraceToggleBtn->setFixedHeight(18);
    mTraceToggleBtn->setToolTip(tr("Show/hide live MIDI FX & Design synth observability trace console"));
    mTraceToggleBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 8px; padding: 0 7px; }"
        "QPushButton:checked { background: #1f618d; color: #ebf5fb; border-color: #5dade2; }");
    telemBar->addWidget(mTraceToggleBtn);
    root->addWidget(telemWidget);

    mTraceConsole = new QTextEdit;
    mTraceConsole->setReadOnly(true);
    mTraceConsole->setMaximumHeight(90);
    mTraceConsole->setVisible(false);
    mTraceConsole->setStyleSheet(
        "QTextEdit { background: #0a0e14; color: #8be9fd; font-family: 'Consolas', 'Courier New', monospace; font-size: 9px; border: 1px solid #21262d; border-radius: 3px; }");
    mTraceConsole->setPlaceholderText(tr("Design Step Sequencer & MIDI FX observability events will appear here..."));
    connect(mTraceToggleBtn, &QPushButton::toggled, mTraceConsole, &QWidget::setVisible);
    root->addWidget(mTraceConsole);

    connect(mLang, &ScProcess::response, this, &StepSeqWidget::onScLangResponse);
    connect(mServer, &ScServer::runningStateChanged, this, &StepSeqWidget::onServerRunningChanged);

    refreshUiFromState();
}

void StepSeqWidget::onXAppendEvaluated(const QString& mode, int promptIndex, const QString& code) {
    if (mode != QStringLiteral("design"))
        return;

    QString label = QStringLiteral("Design Synth");
    QRegularExpression synthRx(QStringLiteral("SynthDef\\(\\s*\\\\(\\w+)\\s*,"));
    auto it = synthRx.globalMatch(code);
    QString lastDef;
    while (it.hasNext()) {
        lastDef = it.next().captured(1);
    }
    if (!lastDef.isEmpty())
        label = lastDef;
    else if (code.contains(QStringLiteral("subtractiveDesign")))
        label = QStringLiteral("subtractiveDesign");

    const QString prefix = (promptIndex > 0) ? QString("D%1").arg(promptIndex) : QStringLiteral("DSN");
    QJsonObject extra;
    extra["prefix"] = prefix;
    extra["label"] = label;
    extra["code_chars"] = code.length();
    recordTraceEvent(QStringLiteral("design_evaluated"),
                     QString("Design X-Append evaluated: %1 %2 (%3 chars)").arg(prefix, label).arg(code.length()),
                     extra, true);
    sendLangRequest(QStringLiteral("stepSeqSetDesignContext"), QString("%1|%2|%3").arg(mode, prefix, label));
    QTimer::singleShot(350, this, [this]() {
        sendLangRequest(QStringLiteral("stepSeqSyncNow"));
    });
}

void StepSeqWidget::setMidiSourcesList(const QList<QPair<QString, QString>>& items, const QString& selectedSpec) {
    mUpdatingUi = true;
    mMidiCtrlCombo->clear();
    for (const auto& pair : items) {
        mMidiCtrlCombo->addItem(pair.first, pair.second);
    }
    int idx = mMidiCtrlCombo->findData(selectedSpec);
    if (idx >= 0)
        mMidiCtrlCombo->setCurrentIndex(idx);
    mUpdatingUi = false;
}

void StepSeqWidget::selectTargetDesignSynth(const QString& trackId, const QString& label) {
    const QString target = !label.trimmed().isEmpty() ? label.trimmed() : trackId.trimmed();
    if (target.isEmpty())
        return;
    recordTraceEvent(QStringLiteral("step_seq_target"),
                     QString("Targeted Step Sequencer to Design synth '%1'").arg(target),
                     QJsonObject(), true);
    sendLangRequest(QStringLiteral("stepSeqSelectTarget"), target);
}

void StepSeqWidget::selectMidiControllerFromOutside(const QString& spec) {
    mUpdatingUi = true;
    int idx = mMidiCtrlCombo->findData(spec);
    if (idx >= 0)
        mMidiCtrlCombo->setCurrentIndex(idx);
    mUpdatingUi = false;
}

void StepSeqWidget::onScLangResponse(const QString& selector, const QString& data) {
    if (selector == QStringLiteral("stepSeqSync")) {
        handleSyncPayload(data);
    } else if (selector == QStringLiteral("stepSeqStepsSync")) {
        handleStepsSyncPayload(data);
    } else if (selector == QStringLiteral("designMidiBound")) {
        handleMidiBoundPayload(data);
    } else if (selector == QStringLiteral("classLibraryRecompiled")) {
        QTimer::singleShot(350, this, [this]() {
            sendLangRequest(QStringLiteral("stepSeqInit"), QString::number(mOscPort));
        });
    }
}

void StepSeqWidget::onServerRunningChanged(bool running, const QString&, int, bool) {
    if (running) {
        sendLangRequest(QStringLiteral("stepSeqSetOscPort"), QString::number(mOscPort));
        QTimer::singleShot(200, this, [this]() {
            sendLangRequest(QStringLiteral("stepSeqSyncNow"));
        });
    } else {
        mState.designActive = false;
        mState.playing = false;
        mInstances.clear();
        mInstancePlayheads.clear();
        mCurrentPlayhead = -1;
        mActiveVoices = 0;
        rebuildSynthTabs();
        refreshUiFromState();
    }
}

void StepSeqWidget::onOscDatagrams() {
    while (mOscSocket->hasPendingDatagrams()) {
        QByteArray datagram;
        datagram.resize(static_cast<int>(mOscSocket->pendingDatagramSize()));
        mOscSocket->readDatagram(datagram.data(), datagram.size());
        try {
            osc::ReceivedPacket pkt(datagram.constData(), static_cast<std::size_t>(datagram.size()));
            if (!pkt.IsMessage())
                continue;
            osc::ReceivedMessage msg(pkt);
            if (std::strcmp(msg.AddressPattern(), "/sq/step") == 0) {
                osc::int32 stepIdx = -1, rawNote = 60, outCount = 0, firstOut = -1;
                osc::int32 ccSent = -1, activeVoices = 0, totalNotes = 0, totalCc = 0, isPlaying = 0;
                const char* seqLabelC = "";
                auto args = msg.ArgumentStream();
                if (msg.ArgumentCount() >= 10) {
                    args >> stepIdx >> rawNote >> outCount >> firstOut >> ccSent >> activeVoices >> totalNotes >> totalCc >> isPlaying >> seqLabelC;
                } else if (msg.ArgumentCount() >= 9) {
                    args >> stepIdx >> rawNote >> outCount >> firstOut >> ccSent >> activeVoices >> totalNotes >> totalCc >> isPlaying;
                } else {
                    args >> stepIdx >> rawNote >> isPlaying;
                }
                const QString seqLabel = QString::fromUtf8(seqLabelC ? seqLabelC : "");
                if (!seqLabel.isEmpty()) {
                    mInstancePlayheads[seqLabel] = isPlaying ? stepIdx : -1;
                }
                mTotalNotesSent = totalNotes;
                mTotalCcSent = totalCc;
                const bool isForSelected = seqLabel.isEmpty() || seqLabel == mState.designLabel;
                if (isForSelected) {
                    mCurrentPlayhead = isPlaying ? stepIdx : -1;
                    mActiveVoices = activeVoices;
                    for (int i = 0; i < 16; ++i) {
                        mStepCols[i]->setPlayhead(mCurrentPlayhead == i);
                    }
                }
                mCountersLabel->setText(QString("Voices: %1 | Notes: %2 | CC: %3")
                    .arg(mActiveVoices).arg(mTotalNotesSent).arg(mTotalCcSent));
            } else if (std::strcmp(msg.AddressPattern(), "/sq/evt") == 0) {
                osc::int32 stepIdx = -1;
                const char* desc = "";
                const char* seqLabelC = "";
                auto args = msg.ArgumentStream();
                if (msg.ArgumentCount() >= 3) {
                    args >> stepIdx >> desc >> seqLabelC;
                } else {
                    args >> stepIdx >> desc;
                }
                const QString seqLabel = QString::fromUtf8(seqLabelC ? seqLabelC : "");
                QString descStr = QString::fromUtf8(desc ? desc : "");
                if (!descStr.isEmpty()) {
                    if (seqLabel.isEmpty() || seqLabel == mState.designLabel) {
                        mLastTransformLabel->setText(QString("Transform: %1").arg(descStr));
                    }
                    if (mTraceConsole && mTraceConsole->isVisible()) {
                        const QString tag = seqLabel.isEmpty() ? QString() : QString("[%1] ").arg(seqLabel.toHtmlEscaped());
                        mTraceConsole->append(QString("<span style='color:#58d68d;'>[%1]</span> %2%3")
                            .arg(QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss.zzz")),
                                 tag,
                                 descStr.toHtmlEscaped()));
                    }
                }
            }
        } catch (...) {
        }
    }
}

void StepSeqWidget::handleSyncPayload(const QString& yamlData) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence() || root.size() < 21)
            return;

        const bool prevActive = mState.designActive;
        const QString prevLabel = mState.designLabel;

        mState.designActive = (root[0].as<int>() != 0);
        mState.designLabel = QString::fromStdString(root[1].as<std::string>());
        mState.designPrefix = QString::fromStdString(root[2].as<std::string>());
        mState.playing = (root[3].as<int>() != 0);
        mState.bpm = root[4].as<float>();
        mState.divIdx = root[5].as<int>();
        mState.numSteps = root[6].as<int>();
        mState.dirMode = root[7].as<int>();
        mState.swing = root[8].as<float>();
        mState.gateScale = root[9].as<float>();
        mState.octaveShift = root[10].as<int>();
        mState.midiChan = root[11].as<int>();
        mState.targetCcNum = root[12].as<int>();
        mState.euclidHits = root[13].as<int>();

        mState.designZones.clear();
        const YAML::Node zonesNode = root[14];
        if (zonesNode && zonesNode.IsSequence()) {
            for (std::size_t i = 0; i < zonesNode.size(); ++i) {
                if (zonesNode[i].IsSequence() && zonesNode[i].size() >= 2) {
                    mState.designZones.append(qMakePair(zonesNode[i][0].as<int>(), zonesNode[i][1].as<int>()));
                }
            }
        }

        mState.designCcTargets.clear();
        const YAML::Node ccNode = root[15];
        if (ccNode && ccNode.IsSequence()) {
            for (std::size_t i = 0; i < ccNode.size(); ++i) {
                if (ccNode[i].IsSequence() && ccNode[i].size() >= 2) {
                    mState.designCcTargets.append(qMakePair(
                        QString::fromStdString(ccNode[i][0].as<std::string>()),
                        ccNode[i][1].as<int>()));
                }
            }
        }

        const YAML::Node sc = root[16];
        if (sc && sc.IsSequence() && sc.size() >= 6) {
            mState.fx.scaleEnabled = (sc[0].as<int>() != 0);
            mState.fx.scaleRoot = sc[1].as<int>();
            mState.fx.scaleIdx = sc[2].as<int>();
            mState.fx.scaleTranspose = sc[3].as<int>();
            mState.fx.scaleFoldMin = sc[4].as<int>();
            mState.fx.scaleFoldMax = sc[5].as<int>();
        }

        const YAML::Node ch = root[17];
        if (ch && ch.IsSequence() && ch.size() >= 5) {
            mState.fx.chordEnabled = (ch[0].as<int>() != 0);
            mState.fx.chordVoicing = ch[1].as<int>();
            mState.fx.chordInversion = ch[2].as<int>();
            mState.fx.chordStrumMs = ch[3].as<float>();
            mState.fx.chordVelDecay = ch[4].as<float>();
        }

        const YAML::Node ap = root[18];
        if (ap && ap.IsSequence() && ap.size() >= 5) {
            mState.fx.arpEnabled = (ap[0].as<int>() != 0);
            mState.fx.arpMode = ap[1].as<int>();
            mState.fx.arpOctaves = ap[2].as<int>();
            mState.fx.arpRateMult = ap[3].as<int>();
            mState.fx.arpGate = ap[4].as<float>();
        }

        const YAML::Node hm = root[19];
        if (hm && hm.IsSequence() && hm.size() >= 5) {
            mState.fx.humanEnabled = (hm[0].as<int>() != 0);
            mState.fx.humanJitterMs = hm[1].as<float>();
            mState.fx.humanVelRand = hm[2].as<float>();
            mState.fx.humanAccent = hm[3].as<float>();
            mState.fx.humanProb = hm[4].as<float>();
        }

        const YAML::Node ec = root[20];
        if (ec && ec.IsSequence() && ec.size() >= 5) {
            mState.fx.echoEnabled = (ec[0].as<int>() != 0);
            mState.fx.echoRepeats = ec[1].as<int>();
            mState.fx.echoDelayMs = ec[2].as<float>();
            mState.fx.echoVelDecay = ec[3].as<float>();
            mState.fx.echoPitchShift = ec[4].as<int>();
        }

        // Optional index 21: parallel per-synth sequencer instances summary
        mInstances.clear();
        if (root.size() >= 22) {
            const YAML::Node instNode = root[21];
            if (instNode && instNode.IsSequence()) {
                for (std::size_t i = 0; i < instNode.size(); ++i) {
                    const YAML::Node row = instNode[i];
                    if (!row.IsSequence() || row.size() < 6)
                        continue;
                    StepSeqInstanceSummary s;
                    s.label = QString::fromStdString(row[0].as<std::string>());
                    s.prefix = QString::fromStdString(row[1].as<std::string>());
                    s.playing = (row[2].as<int>() != 0);
                    s.bpm = row[3].as<float>();
                    s.numSteps = row[4].as<int>();
                    s.activeVoices = row[5].as<int>();
                    mInstances.append(s);
                }
            }
        }

        if (!mState.playing)
            mCurrentPlayhead = -1;
        else if (mInstancePlayheads.contains(mState.designLabel))
            mCurrentPlayhead = mInstancePlayheads.value(mState.designLabel, -1);

        if (mState.designActive && (!prevActive || prevLabel != mState.designLabel)) {
            QJsonObject extra;
            extra["label"] = mState.designLabel;
            extra["prefix"] = mState.designPrefix;
            extra["zones_count"] = mState.designZones.size();
            extra["cc_targets_count"] = mState.designCcTargets.size();
            extra["parallel_sequencers"] = mInstances.size();
            recordTraceEvent(QStringLiteral("design_detected"),
                             QString("Bound to Design synth: %1 (%2 zones, %3 CC targets, %4 sequencer(s))")
                                 .arg(mState.designLabel)
                                 .arg(mState.designZones.size())
                                 .arg(mState.designCcTargets.size())
                                 .arg(qMax(1, mInstances.size())),
                             extra, true);
        } else if (!mState.designActive && prevActive) {
            recordTraceEvent(QStringLiteral("design_lost"),
                             QString("Design synth deactivated (%1)").arg(prevLabel),
                             QJsonObject(), true);
        }

        rebuildSynthTabs();
        refreshUiFromState();
    } catch (...) {
    }
}

void StepSeqWidget::handleMidiBoundPayload(const QString& yamlData) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence() || root.size() < 4)
            return;

        const QString mode = QString::fromStdString(root[0].as<std::string>());
        const QString dev = QString::fromStdString(root[1].as<std::string>());
        const QString uid = QString::fromStdString(root[2].as<std::string>());
        const int rebound = root[3].as<int>();

        mBoundMidiSummary = QString("%1 [%2, uid=%3, %4 MIDIdef(s)]").arg(dev, mode, uid).arg(rebound);
        if (mBoundMidiLabel) {
            mBoundMidiLabel->setText(QString("Bound MIDI: %1 (uid=%2, %3 def)").arg(dev, uid).arg(rebound));
        }
        QJsonObject extra;
        extra["mode"] = mode;
        extra["device"] = dev;
        extra["uid"] = uid;
        extra["rebound_mididefs"] = rebound;
        recordTraceEvent(QStringLiteral("design_midi_bound"),
                         QString("MIDI Controller bound: %1").arg(mBoundMidiSummary),
                         extra, true);
    } catch (...) {
    }
}

void StepSeqWidget::recordTraceEvent(const QString& eventType, const QString& consoleMsg,
                                     const QJsonObject& extra, bool forwardToSessionLog) {
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    const double offsetSec = (mRecStartEpochMs > 0)
        ? qMax(0.0, static_cast<double>(nowMs - mRecStartEpochMs) / 1000.0)
        : 0.0;

    QJsonObject entry;
    entry["ts_iso"] = QDateTime::currentDateTime().toString(Qt::ISODateWithMs);
    entry["epoch_ms"] = static_cast<double>(nowMs);
    if (mRecStartEpochMs > 0)
        entry["offset_sec"] = offsetSec;
    entry["event_type"] = eventType;
    entry["detail"] = consoleMsg;
    if (!extra.isEmpty())
        entry["data"] = extra;

    if (mTraceEvents.size() >= 2000)
        mTraceEvents.removeFirst();
    mTraceEvents.append(entry);

    if (mTraceConsole) {
        const QString ts = QDateTime::currentDateTime().toString(QStringLiteral("HH:mm:ss"));
        mTraceConsole->append(QString("<span style='color:#7fb3d5;'>[%1 %2]</span> %3")
            .arg(ts, eventType.toHtmlEscaped(), consoleMsg.toHtmlEscaped()));
    }

    if (!mRecSessionDir.isEmpty()) {
        // Coalesce disk flushes to avoid synchronous JSON rewrites on every MIDI FX knob drag tick
        if (!property("_traceFlushPending").toBool()) {
            setProperty("_traceFlushPending", true);
            QTimer::singleShot(1500, this, [this]() {
                setProperty("_traceFlushPending", false);
                if (!mRecSessionDir.isEmpty())
                    flushTraceToSessionDir();
            });
        }
    }

    if (forwardToSessionLog) {
        QJsonObject payload = extra;
        payload["detail"] = consoleMsg;
        if (mRecStartEpochMs > 0)
            payload["offset_sec"] = offsetSec;
        emit traceEventRecorded(eventType, payload, consoleMsg);
    }
}

void StepSeqWidget::onMultitrackSessionStarted(const QString& sessionDir, qint64 startedEpochMs) {
    mRecSessionDir = sessionDir;
    mRecStartEpochMs = startedEpochMs;
    mTraceEvents = QJsonArray();
    recordTraceEvent(QStringLiteral("session_started"),
                     QString("Multitrack timeline t0 anchored (%1)").arg(sessionDir),
                     QJsonObject(), false);
}

void StepSeqWidget::onMultitrackSessionStopped(const QString& sessionDir) {
    if (!sessionDir.isEmpty())
        mRecSessionDir = sessionDir;
    recordTraceEvent(QStringLiteral("session_stopped"),
                     QString("Multitrack session finalized (notes=%1, cc=%2)").arg(mTotalNotesSent).arg(mTotalCcSent),
                     QJsonObject(), false);
    flushTraceToSessionDir();
    mRecStartEpochMs = 0;
}

void StepSeqWidget::flushTraceToSessionDir() const {
    if (mRecSessionDir.isEmpty())
        return;
    QDir dir(mRecSessionDir);
    if (!dir.exists())
        return;

    QJsonObject docObj;
    docObj["exported_at"] = QDateTime::currentDateTime().toString(Qt::ISODate);
    docObj["design_label"] = mState.designLabel;
    docObj["design_prefix"] = mState.designPrefix;
    docObj["bound_midi"] = mBoundMidiSummary;
    docObj["total_notes_emitted"] = mTotalNotesSent;
    docObj["total_cc_emitted"] = mTotalCcSent;
    docObj["active_voices_at_end"] = mActiveVoices;
    docObj["bpm"] = mState.bpm;
    docObj["num_steps"] = mState.numSteps;
    docObj["events"] = mTraceEvents;

    QFile f(dir.filePath(QStringLiteral("step_seq_trace.json")));
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(docObj).toJson(QJsonDocument::Indented));
        f.close();
    }
}

void StepSeqWidget::handleStepsSyncPayload(const QString& yamlData) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence())
            return;

        for (std::size_t i = 0; i < root.size() && i < 16; ++i) {
            const YAML::Node row = root[i];
            if (!row.IsSequence() || row.size() < 8)
                continue;
            int idx = row[0].as<int>();
            if (idx < 0 || idx >= 16)
                continue;
            StepSeqStepState& st = mState.steps[idx];
            st.active = (row[1].as<int>() != 0);
            st.note = row[2].as<int>();
            st.vel = row[3].as<int>();
            st.gate = row[4].as<float>();
            st.prob = row[5].as<float>();
            st.ccVal = row[6].as<int>();
            st.ratchet = row[7].as<int>();
        }
        refreshUiFromState();
    } catch (...) {
    }
}

void StepSeqWidget::rebuildSynthTabs() {
    if (!mSynthTabsWidget || !mSynthTabsLayout)
        return;

    while (mSynthTabsLayout->count() > 0) {
        QLayoutItem* item = mSynthTabsLayout->takeAt(0);
        if (item->widget())
            item->widget()->deleteLater();
        delete item;
    }

    if (mInstances.isEmpty()) {
        mSynthTabsWidget->setVisible(false);
        mSynthTabsLayout->addStretch(1);
        return;
    }

    mSynthTabsWidget->setVisible(true);

    QLabel* lbl = new QLabel(tr("Sequencers (%1):").arg(mInstances.size()));
    lbl->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; font-weight: bold; }");
    mSynthTabsLayout->addWidget(lbl);

    for (const StepSeqInstanceSummary& inst : mInstances) {
        const bool isSelected = (inst.label == mState.designLabel);
        QFrame* pill = new QFrame;
        pill->setStyleSheet(isSelected
            ? "QFrame { background: #2c2010; border: 1px solid #f59e0b; border-radius: 4px; }"
            : "QFrame { background: #161b22; border: 1px solid #30363d; border-radius: 4px; }");
        QHBoxLayout* pLay = new QHBoxLayout(pill);
        pLay->setContentsMargins(3, 1, 3, 1);
        pLay->setSpacing(3);

        QPushButton* playToggle = new QPushButton(inst.playing ? QString::fromUtf8("\xE2\x96\xA0") : QString::fromUtf8("\xE2\x96\xB6"));
        playToggle->setFixedSize(18, 18);
        playToggle->setToolTip(inst.playing
            ? tr("Stop %1 sequencer").arg(inst.label)
            : tr("Play %1 sequencer in parallel").arg(inst.label));
        playToggle->setStyleSheet(inst.playing
            ? "QPushButton { background: #145a32; color: #2ecc71; border: 1px solid #2ecc71; border-radius: 3px; font-size: 9px; padding: 0; }"
            : "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0; }");
        const QString targetLbl = inst.label;
        const bool nextOn = !inst.playing;
        connect(playToggle, &QPushButton::clicked, this, [this, targetLbl, nextOn]() {
            sendLangRequest(QStringLiteral("stepSeqSetPlayingFor"),
                            QString("%1|%2").arg(targetLbl).arg(nextOn ? 1 : 0));
        });
        pLay->addWidget(playToggle);

        const QString title = inst.prefix.isEmpty()
            ? QString("%1 · %2 BPM").arg(inst.label).arg(qRound(inst.bpm))
            : QString("%1 %2 · %3 BPM").arg(inst.prefix, inst.label).arg(qRound(inst.bpm));
        QPushButton* selBtn = new QPushButton(title);
        selBtn->setFixedHeight(18);
        selBtn->setToolTip(tr("Edit %1's independent Step Sequencer (%2 steps)").arg(inst.label).arg(inst.numSteps));
        selBtn->setStyleSheet(isSelected
            ? "QPushButton { background: transparent; color: #fde68a; border: none; font-size: 9px; font-weight: bold; padding: 0 4px; }"
            : "QPushButton { background: transparent; color: #c9d1d9; border: none; font-size: 9px; padding: 0 4px; }");
        connect(selBtn, &QPushButton::clicked, this, [this, targetLbl]() {
            selectTargetDesignSynth(QString(), targetLbl);
        });
        pLay->addWidget(selBtn);

        mSynthTabsLayout->addWidget(pill);
    }

    mSynthTabsLayout->addStretch(1);
}

void StepSeqWidget::refreshUiFromState() {
    mUpdatingUi = true;

    if (mState.designActive) {
        const QString title = mState.designPrefix.isEmpty()
            ? mState.designLabel
            : QString("%1 %2").arg(mState.designPrefix, mState.designLabel);
        mDesignBadgeLabel->setText(title);
        mDesignBadgeLabel->setStyleSheet(
            "QLabel { background: #b45309; color: #ffffff; border: 1px solid #f59e0b; padding: 1px 8px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        mNoDesignHintLabel->setVisible(false);
    } else {
        mDesignBadgeLabel->setText(tr("No Design Synth"));
        mDesignBadgeLabel->setStyleSheet(
            "QLabel { background: #1f2833; color: #8b949e; border: 1px solid #30363d; padding: 1px 7px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        mNoDesignHintLabel->setVisible(true);
    }

    mPlayBtn->setEnabled(mState.designActive);
    mPlayBtn->setChecked(mState.playing);
    mPlayBtn->setText(mState.playing ? tr("Stop") : tr("Play"));
    mAdaptBtn->setEnabled(mState.designActive);

    mBpmSpin->setValue(qRound(mState.bpm));
    mDivCombo->setCurrentIndex(qBound(0, mState.divIdx, 5));
    mState.numSteps = qBound(1, mState.numSteps, 16);
    mStepsLabel->setText(tr("%1 stp").arg(mState.numSteps));
    mStepRemoveBtn->setEnabled(mState.numSteps > 1);
    mStepAddBtn->setEnabled(mState.numSteps < 16);
    mDirCombo->setCurrentIndex(qBound(0, mState.dirMode, 4));
    int octIdx = mOctaveCombo->findData(mState.octaveShift);
    if (octIdx >= 0) mOctaveCombo->setCurrentIndex(octIdx);
    mSwingSpin->setValue(qRound(mState.swing * 100.0f));
    mGateSpin->setValue(qRound(mState.gateScale * 100.0f));

    if (mState.designZones.isEmpty()) {
        const QString zText = mState.designActive ? tr("Zones: Full Range (0-127)") : tr("Zones: waiting for Design synth");
        mZonesLabel->setText(zText);
        mZonesLabel->setToolTip(zText);
    } else {
        QStringList parts;
        for (int i = 0; i < mState.designZones.size(); ++i) {
            parts << QString("Z%1:%2-%3")
                         .arg(i + 1)
                         .arg(formatMidiNote(mState.designZones[i].first), formatMidiNote(mState.designZones[i].second));
        }
        const QString zText = tr("Zones: %1").arg(parts.join(QStringLiteral(" | ")));
        mZonesLabel->setText(zText);
        mZonesLabel->setToolTip(zText);
    }

    mCcTargetCombo->clear();
    if (mState.designCcTargets.isEmpty()) {
        mCcTargetCombo->addItem(QStringLiteral("cutoff (CC 74)"), 74);
        mCcTargetCombo->addItem(QStringLiteral("mod (CC 1)"), 1);
    } else {
        for (const auto& pair : mState.designCcTargets) {
            mCcTargetCombo->addItem(QString("%1 (CC %2)").arg(pair.first).arg(pair.second), pair.second);
        }
    }
    int ccIdx = mCcTargetCombo->findData(mState.targetCcNum);
    if (ccIdx >= 0) mCcTargetCombo->setCurrentIndex(ccIdx);

    for (int i = 0; i < 16; ++i) {
        const bool vis = (i < mState.numSteps);
        mStepCols[i]->setVisible(vis);
        if (vis)
            mStepCols[i]->syncFromState(mState.steps[i], true, mCurrentPlayhead == i);
    }
    mFxInspector->syncFromState(mState.fx);

    mUpdatingUi = false;
}

void StepSeqWidget::sendTransportToLang() {
    QString payload = QString("%1|%2|%3|%4|%5|%6|%7|%8|%9|%10")
        .arg(mState.bpm, 0, 'f', 1)
        .arg(mState.divIdx)
        .arg(mState.numSteps)
        .arg(mState.dirMode)
        .arg(mState.swing, 0, 'f', 3)
        .arg(mState.gateScale, 0, 'f', 3)
        .arg(mState.octaveShift)
        .arg(mState.midiChan)
        .arg(mState.targetCcNum)
        .arg(mState.euclidHits);
    sendLangRequest(QStringLiteral("stepSeqSetTransport"), payload);
}

void StepSeqWidget::sendStepToLang(int idx, const StepSeqStepState& st) {
    QString payload = QString("%1|%2|%3|%4|%5|%6|%7|%8")
        .arg(idx)
        .arg(st.active ? 1 : 0)
        .arg(st.note)
        .arg(st.vel)
        .arg(st.gate, 0, 'f', 3)
        .arg(st.prob, 0, 'f', 3)
        .arg(st.ccVal)
        .arg(st.ratchet);
    sendLangRequest(QStringLiteral("stepSeqSetStep"), payload);
}

void StepSeqWidget::sendLangRequest(const QString& cmd, const QString& data) {
    if (!mLang || mLang->state() != QProcess::Running)
        return;
    mLang->sendRequest(QStringLiteral("sq"), cmd, data);
}

// ============================================================================
// StepSeqDocklet
// ============================================================================

StepSeqDocklet::StepSeqDocklet(ScProcess* scLang, ScServer* scServer, QWidget* parent)
    : Docklet(tr("Design Step Sequencer"), parent) {
    setAllowedAreas(Qt::BottomDockWidgetArea | Qt::TopDockWidgetArea | Qt::LeftDockWidgetArea | Qt::RightDockWidgetArea);
    mStepSeqWidget = new StepSeqWidget(scLang, scServer);
    mStepSeqWidget->setMinimumHeight(215);
    mStepSeqWidget->setMinimumWidth(280);
    setWidget(mStepSeqWidget);
}

} // namespace ScIDE
