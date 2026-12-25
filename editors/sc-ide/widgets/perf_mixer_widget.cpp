/*
    SuperCollider Qt IDE — Adaptive Performance Mixer
    Copyright (c) 2026 SuperCollider AI-Assist Contributors

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/

#include "perf_mixer_widget.hpp"
#include "util/flow_layout.hpp"
#include "../core/sc_process.hpp"
#include "../core/sc_server.hpp"

#include <QApplication>
#include <QDateTime>
#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QGridLayout>
#include <QHBoxLayout>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLineEdit>
#include <QMessageBox>
#include <QMouseEvent>
#include <QPainter>
#include <QProgressDialog>
#include <QRegularExpression>
#include <QScrollBar>
#include <QSettings>
#include <QStandardPaths>
#include <QStorageInfo>
#include <QThread>
#include <QVBoxLayout>
#include <QWheelEvent>

#include <cmath>
#include <cstdint>
#include <cstring>
#include <osc/OscOutboundPacketStream.h>
#include <osc/OscReceivedElements.h>
#include <yaml-cpp/yaml.h>

namespace ScIDE {

namespace {

static const char* kRecBufferSettingsOrg = "SuperCollider";
static const char* kRecBufferSettingsApp = "PerfMixer";
static const char* kRecBufferDirKey = "multitrackBufferDir";
static const char* kRecLastSaveDirKey = "multitrackLastSaveDir";

inline uint16_t readLe16(const uchar* p) {
    return static_cast<uint16_t>(p[0]) | (static_cast<uint16_t>(p[1]) << 8);
}

inline uint32_t readLe32(const uchar* p) {
    return static_cast<uint32_t>(p[0]) | (static_cast<uint32_t>(p[1]) << 8)
        | (static_cast<uint32_t>(p[2]) << 16) | (static_cast<uint32_t>(p[3]) << 24);
}

inline void writeLe32(QFile& f, uint32_t v) {
    char b[4];
    b[0] = static_cast<char>(v & 0xFF);
    b[1] = static_cast<char>((v >> 8) & 0xFF);
    b[2] = static_cast<char>((v >> 16) & 0xFF);
    b[3] = static_cast<char>((v >> 24) & 0xFF);
    f.write(b, 4);
}

QString formatDurationMMSS(double sec) {
    int total = qMax(0, static_cast<int>(std::round(sec)));
    int mins = total / 60;
    int secs = total % 60;
    return QString("%1:%2").arg(mins, 2, 10, QLatin1Char('0')).arg(secs, 2, 10, QLatin1Char('0'));
}

QString formatBytesHuman(qint64 bytes) {
    if (bytes >= 1024LL * 1024 * 1024)
        return QString("%1 GB").arg(static_cast<double>(bytes) / (1024.0 * 1024.0 * 1024.0), 0, 'f', 1);
    if (bytes >= 1024LL * 1024)
        return QString("%1 MB").arg(static_cast<double>(bytes) / (1024.0 * 1024.0), 0, 'f', 1);
    return QString("%1 KB").arg(qMax<qint64>(1, bytes / 1024));
}

bool wavHasNonSilentAudio(const QString& wavPath) {
    QFile f(wavPath);
    if (!f.open(QIODevice::ReadOnly))
        return false;
    const qint64 fileSize = f.size();
    if (fileSize <= 44)
        return false;

    QByteArray riffHdr = f.read(12);
    if (riffHdr.size() != 12 || riffHdr.left(4) != "RIFF" || riffHdr.mid(8, 4) != "WAVE")
        return false;

    QByteArray fmtChunk;
    qint64 dataOffset = -1;
    qint64 dataSize = 0;

    while (!f.atEnd() && f.pos() + 8 <= fileSize) {
        QByteArray chHdr = f.read(8);
        if (chHdr.size() != 8)
            break;
        const QByteArray chId = chHdr.left(4);
        const uint32_t chSize = readLe32(reinterpret_cast<const uchar*>(chHdr.constData() + 4));
        const qint64 chunkDataPos = f.pos();
        const qint64 remaining = fileSize - chunkDataPos;
        const qint64 safeSize = qMin<qint64>(chSize, remaining);

        if (chId == "fmt ") {
            fmtChunk = f.read(safeSize);
        } else if (chId == "data") {
            dataOffset = chunkDataPos;
            dataSize = safeSize;
            break;
        }
        qint64 nextPos = chunkDataPos + safeSize + (safeSize & 1);
        if (nextPos <= chunkDataPos || nextPos > fileSize)
            break;
        f.seek(nextPos);
    }

    if (fmtChunk.size() < 16 || dataOffset < 0 || dataSize <= 0)
        return false;

    const uchar* fp = reinterpret_cast<const uchar*>(fmtChunk.constData());
    const uint16_t audioFmt = readLe16(fp + 0);
    const uint16_t bitsPerSample = readLe16(fp + 14);
    if (!f.seek(dataOffset))
        return false;

    const qint64 kChunk = 256 * 1024;
    QByteArray buf;
    buf.resize(static_cast<int>(qMin<qint64>(kChunk, dataSize)));
    qint64 rem = dataSize;

    while (rem > 0) {
        const qint64 toRead = qMin<qint64>(rem, buf.size());
        const qint64 got = f.read(buf.data(), toRead);
        if (got <= 0)
            break;
        if (audioFmt == 3 && bitsPerSample == 32) {
            const qint64 n = got / 4;
            const float* samples = reinterpret_cast<const float*>(buf.constData());
            for (qint64 i = 0; i < n; ++i) {
                if (std::isfinite(samples[i]) && std::abs(samples[i]) > 1e-6f)
                    return true;
            }
        } else if (audioFmt == 1 && bitsPerSample == 16) {
            const qint64 n = got / 2;
            const int16_t* samples = reinterpret_cast<const int16_t*>(buf.constData());
            for (qint64 i = 0; i < n; ++i) {
                if (samples[i] != 0)
                    return true;
            }
        } else {
            // Unknown PCM format: conservatively treat any non-zero byte as active audio
            for (qint64 i = 0; i < got; ++i) {
                if (buf[i] != 0)
                    return true;
            }
        }
        rem -= got;
    }
    return false;
}

bool prependSilenceToWav(const QString& srcPath, const QString& dstPath, double offsetSec, double fallbackSampleRate) {
    QFile in(srcPath);
    if (!in.open(QIODevice::ReadOnly))
        return false;

    const qint64 fileSize = in.size();
    if (fileSize < 44)
        return false;

    QByteArray riffHdr = in.read(12);
    if (riffHdr.size() != 12 || riffHdr.left(4) != "RIFF" || riffHdr.mid(8, 4) != "WAVE")
        return false;

    QByteArray fmtChunk;
    qint64 dataOffset = -1;
    qint64 dataSize = 0;

    while (!in.atEnd() && in.pos() + 8 <= fileSize) {
        QByteArray chHdr = in.read(8);
        if (chHdr.size() != 8)
            break;
        const QByteArray chId = chHdr.left(4);
        const uint32_t chSize = readLe32(reinterpret_cast<const uchar*>(chHdr.constData() + 4));
        const qint64 chunkDataPos = in.pos();
        const qint64 remaining = fileSize - chunkDataPos;
        const qint64 safeSize = qMin<qint64>(chSize, remaining);

        if (chId == "fmt ") {
            fmtChunk = in.read(safeSize);
        } else if (chId == "data") {
            dataOffset = chunkDataPos;
            dataSize = safeSize;
            break;
        }
        qint64 nextPos = chunkDataPos + safeSize + (safeSize & 1);
        if (nextPos <= chunkDataPos || nextPos > fileSize)
            break;
        in.seek(nextPos);
    }

    if (fmtChunk.size() < 16 || dataOffset < 0)
        return false;

    const uchar* fp = reinterpret_cast<const uchar*>(fmtChunk.constData());
    const uint16_t numChannels = readLe16(fp + 2);
    const uint32_t sampleRate = readLe32(fp + 4);
    const uint16_t blockAlign = readLe16(fp + 12);
    if (numChannels == 0 || blockAlign == 0)
        return false;

    const double effectiveSr = (sampleRate > 0) ? static_cast<double>(sampleRate) : fallbackSampleRate;
    const qint64 silenceFrames = (offsetSec > 0.001) ? qRound64(offsetSec * effectiveSr) : 0;
    const qint64 silenceBytes = silenceFrames * static_cast<qint64>(blockAlign);

    // Clamp to standard RIFF 32-bit unsigned size limit (leaves room for header)
    const qint64 maxDataBytes = static_cast<qint64>(0xFFFFFF00ULL) - fmtChunk.size() - 64;
    if (silenceBytes + dataSize > maxDataBytes)
        return false;

    const uint32_t outDataSize = static_cast<uint32_t>(silenceBytes + dataSize);
    const uint32_t fmtSize = static_cast<uint32_t>(fmtChunk.size());
    const uint32_t fmtPad = fmtSize & 1;
    const uint32_t riffSize = 4u + 8u + fmtSize + fmtPad + 8u + outDataSize + (outDataSize & 1u);

    QFile out(dstPath);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;

    out.write("RIFF", 4);
    writeLe32(out, riffSize);
    out.write("WAVE", 4);

    out.write("fmt ", 4);
    writeLe32(out, fmtSize);
    out.write(fmtChunk);
    if (fmtPad) {
        char z = 0;
        out.write(&z, 1);
    }

    out.write("data", 4);
    writeLe32(out, outDataSize);

    // Stream leading silence in 1 MB blocks
    if (silenceBytes > 0) {
        const qint64 kChunk = 1024 * 1024;
        QByteArray zeros(static_cast<int>(qMin(kChunk, silenceBytes)), '\0');
        qint64 rem = silenceBytes;
        while (rem > 0) {
            const qint64 toWrite = qMin<qint64>(rem, zeros.size());
            if (out.write(zeros.constData(), toWrite) != toWrite) {
                out.close();
                QFile::remove(dstPath);
                return false;
            }
            rem -= toWrite;
        }
    }

    // Stream raw audio PCM payload in 1 MB blocks
    if (!in.seek(dataOffset)) {
        out.close();
        QFile::remove(dstPath);
        return false;
    }
    {
        const qint64 kChunk = 1024 * 1024;
        QByteArray buf;
        buf.resize(static_cast<int>(qMin<qint64>(kChunk, qMax<qint64>(1, dataSize))));
        qint64 rem = dataSize;
        while (rem > 0) {
            const qint64 toRead = qMin<qint64>(rem, buf.size());
            const qint64 got = in.read(buf.data(), toRead);
            if (got <= 0)
                break;
            if (out.write(buf.constData(), got) != got) {
                out.close();
                QFile::remove(dstPath);
                return false;
            }
            rem -= got;
        }
    }

    if (outDataSize & 1u) {
        char z = 0;
        out.write(&z, 1);
    }

    out.flush();
    if (out.error() != QFile::NoError) {
        out.close();
        QFile::remove(dstPath);
        return false;
    }
    return true;
}

float dbToAmp(float db) {
    if (db <= -59.9f)
        return 0.0f;
    return std::pow(10.0f, db / 20.0f);
}

QString formatDb(float db) {
    if (db <= -59.9f)
        return QStringLiteral("-inf");
    return QString("%1%2").arg(db > 0.05f ? "+" : "").arg(db, 0, 'f', 1);
}

QColor badgeColor(const QString& badge) {
    if (badge == QStringLiteral("APP"))
        return QColor(0x27ae60);
    if (badge == QStringLiteral("GEN"))
        return QColor(0x2980b9);
    if (badge == QStringLiteral("CMP"))
        return QColor(0x8e44ad);
    if (badge == QStringLiteral("DSN"))
        return QColor(0xd35400);
    if (badge == QStringLiteral("VOX"))
        return QColor(0x16a085);
    return QColor(0x5d6d7e);
}

QString modeInitial(const QString& mode) {
    if (mode == QStringLiteral("compose"))
        return QStringLiteral("C");
    if (mode == QStringLiteral("design"))
        return QStringLiteral("D");
    if (mode == QStringLiteral("generate"))
        return QStringLiteral("G");
    return QStringLiteral("A");
}

QString midiNoteName(float midi) {
    static const char* names[12] = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" };
    int m = qBound(0, static_cast<int>(std::round(midi)), 127);
    int oct = (m / 12) - 1;
    return QString("%1%2").arg(names[m % 12]).arg(oct);
}

} // namespace

// ============================================================================
// MixerRotaryKnob
// ============================================================================

MixerRotaryKnob::MixerRotaryKnob(const QString& title, float minVal, float maxVal, float defaultVal,
                                 bool logarithmic, const QColor& accent, QWidget* parent):
    QWidget(parent),
    mTitle(title),
    mMin(minVal),
    mMax(maxVal),
    mDefault(defaultVal),
    mValue(defaultVal),
    mLog(logarithmic),
    mAccent(accent) {
    setFixedSize(50, 50);
    setCursor(Qt::SizeVerCursor);
    setToolTip(QString("%1 (Double-click to reset)").arg(title));
}

float MixerRotaryKnob::valueToNorm(float v) const {
    float clamped = qBound(mMin, v, mMax);
    if (mLog && mMin > 0.0f && mMax > mMin) {
        return std::log(clamped / mMin) / std::log(mMax / mMin);
    }
    return (mMax > mMin) ? (clamped - mMin) / (mMax - mMin) : 0.0f;
}

float MixerRotaryKnob::normToValue(float n) const {
    float cn = qBound(0.0f, n, 1.0f);
    if (mLog && mMin > 0.0f && mMax > mMin) {
        return mMin * std::pow(mMax / mMin, cn);
    }
    return mMin + cn * (mMax - mMin);
}

void MixerRotaryKnob::setValue(float v, bool emitSignal) {
    float clamped = qBound(mMin, v, mMax);
    if (std::abs(clamped - mValue) > 1e-5f) {
        mValue = clamped;
        update();
        if (emitSignal)
            emit valueChanged(mValue);
    }
}

void MixerRotaryKnob::paintEvent(QPaintEvent*) {
    QPainter p(this);
    p.setRenderHint(QPainter::Antialiasing, true);

    const int w = width();
    const int h = height();
    const bool compact = (h < 47);
    const int dialSize = compact ? 20 : 24;
    const int cx = w / 2;
    const int cy = compact ? 12 : 14;
    QRectF arcRect(cx - dialSize / 2.0, cy - dialSize / 2.0, dialSize, dialSize);

    QFont f = font();
    f.setPixelSize(compact ? 8 : 9);
    p.setFont(f);

    QPen bgPen(QColor(0x2c3e50), compact ? 2.4 : 2.8, Qt::SolidLine, Qt::RoundCap);
    p.setPen(bgPen);
    p.drawArc(arcRect, 225 * 16, -270 * 16);

    float norm = valueToNorm(mValue);
    QPen valPen(mAccent, compact ? 2.4 : 2.8, Qt::SolidLine, Qt::RoundCap);
    p.setPen(valPen);
    if (mBipolar) {
        float centerNorm = valueToNorm(mDefault);
        int startDeg = static_cast<int>((225.0f - centerNorm * 270.0f) * 16.0f);
        int spanDeg = static_cast<int>(-(norm - centerNorm) * 270.0f * 16.0f);
        p.drawArc(arcRect, startDeg, spanDeg);
    } else {
        int spanDeg = static_cast<int>(-norm * 270.0f * 16.0f);
        p.drawArc(arcRect, 225 * 16, spanDeg);
    }

    const qreal bodyR = compact ? 6.5 : 8.0;
    const float tipR = compact ? 5.5f : 7.0f;
    p.setBrush(QColor(0x1f2833));
    p.setPen(QPen(QColor(0x4a5568), 1.0));
    p.drawEllipse(QPointF(cx, cy), bodyR, bodyR);

    float angleRad = (225.0f - norm * 270.0f) * 3.14159265f / 180.0f;
    QPointF tip(cx + std::cos(angleRad) * tipR, cy - std::sin(angleRad) * tipR);
    p.setPen(QPen(Qt::white, 1.6, Qt::SolidLine, Qt::RoundCap));
    p.drawLine(QPointF(cx, cy), tip);

    const int valY = compact ? 23 : 27;
    const int titleY = compact ? 33 : 38;
    const int lineH = compact ? 10 : 11;

    QString valStr = mFormatter ? mFormatter(mValue) : QString::number(mValue, 'f', 2);
    p.setPen(QColor(0xecf0f1));
    p.drawText(QRect(0, valY, w, lineH), Qt::AlignCenter, valStr);

    p.setPen(QColor(0x85929e));
    p.drawText(QRect(0, titleY, w, lineH), Qt::AlignCenter, mTitle);
}

void MixerRotaryKnob::mousePressEvent(QMouseEvent* e) {
    if (e->button() == Qt::LeftButton) {
        mDragging = true;
        mDragStartY = static_cast<int>(e->globalPosition().y());
        mDragStartNorm = valueToNorm(mValue);
        e->accept();
    }
}

void MixerRotaryKnob::mouseMoveEvent(QMouseEvent* e) {
    if (!mDragging)
        return;
    int dy = mDragStartY - static_cast<int>(e->globalPosition().y());
    float sens = (e->modifiers() & Qt::ShiftModifier) ? 450.0f : 140.0f;
    float newNorm = qBound(0.0f, mDragStartNorm + dy / sens, 1.0f);
    setValue(normToValue(newNorm), true);
    e->accept();
}

void MixerRotaryKnob::mouseDoubleClickEvent(QMouseEvent* e) {
    if (e->button() == Qt::LeftButton) {
        setValue(mDefault, true);
        e->accept();
    }
}

void MixerRotaryKnob::wheelEvent(QWheelEvent* e) {
    float step = (e->modifiers() & Qt::ShiftModifier) ? 0.01f : 0.04f;
    float dir = (e->angleDelta().y() > 0) ? 1.0f : -1.0f;
    float newNorm = qBound(0.0f, valueToNorm(mValue) + dir * step, 1.0f);
    setValue(normToValue(newNorm), true);
    e->accept();
}

// ============================================================================
// StereoLevelMeter
// ============================================================================

StereoLevelMeter::StereoLevelMeter(QWidget* parent): QWidget(parent) {
    setFixedWidth(16);
    setMinimumHeight(56);
}

void StereoLevelMeter::setLevels(float peakL, float rmsL, float peakR, float rmsR, bool clipped) {
    mPeakL = qBound(0.0f, peakL, 1.5f);
    mRmsL = qBound(0.0f, rmsL, 1.5f);
    mPeakR = qBound(0.0f, peakR, 1.5f);
    mRmsR = qBound(0.0f, rmsR, 1.5f);
    mClipped = clipped;
    update();
}

void StereoLevelMeter::paintEvent(QPaintEvent*) {
    QPainter p(this);
    const int w = width();
    const int h = height();
    p.fillRect(0, 0, w, h, QColor(0x0d1117));

    auto ampToNorm = [](float amp) -> float {
        if (amp <= 0.0005f)
            return 0.0f;
        float db = 20.0f * std::log10(amp);
        return qBound(0.0f, (db + 60.0f) / 60.0f, 1.0f);
    };

    const int barW = 5;
    const int gap = 2;
    const int xL = 2;
    const int xR = xL + barW + gap;
    const int clipH = 4;
    const int meterTop = clipH + 2;
    const int meterH = qMax(4, h - meterTop - 1);

    auto drawBar = [&](int x, float rms, float peak) {
        float nRms = ampToNorm(rms);
        float nPeak = ampToNorm(peak);
        int fillH = static_cast<int>(nRms * meterH);
        if (fillH > 0) {
            QLinearGradient grad(0, meterTop + meterH, 0, meterTop);
            grad.setColorAt(0.0, QColor(0x2ecc71));
            grad.setColorAt(0.72, QColor(0xf1c40f));
            grad.setColorAt(0.92, QColor(0xe74c3c));
            p.fillRect(x, meterTop + meterH - fillH, barW, fillH, grad);
        }
        int peakY = meterTop + meterH - static_cast<int>(nPeak * meterH);
        if (nPeak > 0.02f) {
            QColor pkCol = (nPeak > 0.92f) ? QColor(0xe74c3c) : QColor(0xd5f5e3);
            p.fillRect(x, qBound(meterTop, peakY, meterTop + meterH - 2), barW, 2, pkCol);
        }
    };

    drawBar(xL, mRmsL, mPeakL);
    drawBar(xR, mRmsR, mPeakR);
    p.fillRect(xL, 1, barW * 2 + gap, clipH, mClipped ? QColor(0xe74c3c) : QColor(0x1c2833));
}

// ============================================================================
// MixerChannelStrip
// ============================================================================

MixerChannelStrip::MixerChannelStrip(const QString& trackId, QWidget* parent):
    QFrame(parent),
    mTrackId(trackId) {
    setFixedWidth(114);
    setFrameShape(QFrame::StyledPanel);

    QVBoxLayout* root = new QVBoxLayout(this);
    root->setContentsMargins(4, 4, 4, 4);
    root->setSpacing(3);

    // Top row: Origin Badge
    QHBoxLayout* topRow = new QHBoxLayout;
    topRow->setContentsMargins(0, 0, 0, 0);
    topRow->setSpacing(2);

    mBadgeLabel = new QLabel(QStringLiteral("APP"));
    mBadgeLabel->setAlignment(Qt::AlignCenter);
    mBadgeLabel->setFixedHeight(14);
    mBadgeLabel->setStyleSheet("QLabel { font-size: 8px; font-weight: bold; color: #fff; border-radius: 2px; padding: 0 5px; }");
    topRow->addWidget(mBadgeLabel);
    topRow->addStretch();
    root->addLayout(topRow);

    // Track Name (includes prompt initial + index, e.g. "A5 saoLuisBell")
    mNameLabel = new QLabel(trackId);
    mNameLabel->setAlignment(Qt::AlignCenter);
    mNameLabel->setStyleSheet("QLabel { color: #ecf0f1; font-size: 10px; font-weight: bold; }");
    root->addWidget(mNameLabel);

    // 10 FX Pills: Row 0 = Core (FLT, DST, CMP, DLY, REV); Row 1 = Creative (STT, SPC, PIT, GAT, RES)
    QGridLayout* fxGrid = new QGridLayout;
    fxGrid->setContentsMargins(0, 0, 0, 0);
    fxGrid->setSpacing(2);
    const char* fxNames[10] = { "FL", "DS", "CM", "DL", "RV", "ST", "SP", "PT", "GT", "RS" };
    const char* fxTips[10] = {
        "Filter (Core)", "Distortion (Core)", "Compressor (Core)", "Delay (Core)", "Reverb (Core)",
        "Stutter / Micro-Looper (Creative)", "Spectral Freeze / Smear (Creative)",
        "Pitch / Freq Shifter + Shimmer (Creative)", "Gate / Trem / Pan / Ring (Creative)",
        "Modal Chord Resonator (Creative)"
    };
    const char* fxKeys[10] = {
        "filter", "dist", "comp", "delay", "reverb",
        "stutter", "spectral", "pitch", "gate", "reson"
    };
    const char* fxColors[10] = {
        "#1abc9c", "#e67e22", "#5dade2", "#2ecc71", "#af7ac5",
        "#e84393", "#00cec9", "#fdcb6e", "#a3cb38", "#ff7675"
    };
    for (int i = 0; i < 10; ++i) {
        QPushButton* btn = new QPushButton(fxNames[i]);
        btn->setCheckable(true);
        btn->setFixedHeight(14);
        btn->setToolTip(QString::fromLatin1(fxTips[i]));
        btn->setStyleSheet(
            QString("QPushButton { background: #1c2430; color: #7f8c8d; border: 1px solid #2c3e50; border-radius: 2px; font-size: 7px; font-weight: bold; padding: 0; }"
                    "QPushButton:checked { background: %1; color: #111; border-color: %1; }")
                .arg(fxColors[i]));
        QString slot = QString::fromLatin1(fxKeys[i]);
        connect(btn, &QPushButton::clicked, this, [this, slot](bool checked) {
            if (!mUpdatingUi) {
                emit selectedRequested(mTrackId);
                emit fxToggleRequested(mTrackId, slot, checked);
            }
        });
        mFxBtns[i] = btn;
        fxGrid->addWidget(btn, i / 5, i % 5);
    }
    root->addLayout(fxGrid);

    // Pan Knob
    QHBoxLayout* panRow = new QHBoxLayout;
    panRow->setContentsMargins(0, 0, 0, 0);
    panRow->addStretch();
    mPanKnob = new MixerRotaryKnob(tr("PAN"), -1.0f, 1.0f, 0.0f, false, QColor(0x5dade2));
    mPanKnob->setBipolar(true);
    mPanKnob->setFormatter([](float v) {
        if (std::abs(v) < 0.03f)
            return QStringLiteral("C");
        int pct = static_cast<int>(std::round(std::abs(v) * 100.0f));
        return QString("%1%2").arg(v < 0 ? "L" : "R").arg(pct);
    });
    connect(mPanKnob, &MixerRotaryKnob::valueChanged, this, [this](float val) {
        if (!mUpdatingUi)
            emit panChanged(mTrackId, val);
    });
    panRow->addWidget(mPanKnob);
    panRow->addStretch();
    root->addLayout(panRow);

    // Fader + Meter row
    QHBoxLayout* faderRow = new QHBoxLayout;
    faderRow->setContentsMargins(2, 0, 2, 0);
    faderRow->setSpacing(5);

    mFader = new QSlider(Qt::Vertical);
    mFader->setRange(-600, 120); // tenths of dB: -60.0 to +12.0
    mFader->setValue(0);
    mFader->setMinimumHeight(56);
    mFader->installEventFilter(this);
    mFader->setStyleSheet(
        "QSlider::groove:vertical { background: #0d1117; width: 6px; border-radius: 3px; border: 1px solid #2c3e50; }"
        "QSlider::handle:vertical { background: #d0d7de; border: 1px solid #57606a; height: 12px; margin: 0 -5px; border-radius: 2px; }"
        "QSlider::handle:vertical:hover { background: #ffffff; }");
    connect(mFader, &QSlider::valueChanged, this, [this](int val) {
        float db = val / 10.0f;
        mDbLabel->setText(formatDb(db) + " dB");
        if (!mUpdatingUi)
            emit volumeChanged(mTrackId, db);
    });

    mMeter = new StereoLevelMeter;
    faderRow->addStretch();
    faderRow->addWidget(mFader);
    faderRow->addWidget(mMeter);
    faderRow->addStretch();
    root->addLayout(faderRow, 1);

    // dB Readout
    mDbLabel = new QLabel(QStringLiteral("0.0 dB"));
    mDbLabel->setAlignment(Qt::AlignCenter);
    mDbLabel->setStyleSheet("QLabel { color: #aeb6bf; font-size: 9px; font-family: 'Consolas', monospace; }");
    root->addWidget(mDbLabel);

    // Mute / Solo buttons
    QHBoxLayout* msRow = new QHBoxLayout;
    msRow->setContentsMargins(0, 0, 0, 0);
    msRow->setSpacing(3);

    mMuteBtn = new QPushButton(QStringLiteral("M"));
    mMuteBtn->setCheckable(true);
    mMuteBtn->setFixedHeight(17);
    mMuteBtn->setStyleSheet(
        "QPushButton { background: #1c2430; color: #95a5a6; border: 1px solid #2c3e50; border-radius: 2px; font-size: 9px; font-weight: bold; }"
        "QPushButton:checked { background: #c0392b; color: #fff; border-color: #e74c3c; }");
    connect(mMuteBtn, &QPushButton::clicked, this, [this](bool checked) {
        if (!mUpdatingUi)
            emit muteToggled(mTrackId, checked);
    });

    mSoloBtn = new QPushButton(QStringLiteral("S"));
    mSoloBtn->setCheckable(true);
    mSoloBtn->setFixedHeight(17);
    mSoloBtn->setStyleSheet(
        "QPushButton { background: #1c2430; color: #95a5a6; border: 1px solid #2c3e50; border-radius: 2px; font-size: 9px; font-weight: bold; }"
        "QPushButton:checked { background: #d4ac0d; color: #111; border-color: #f4d03f; }");
    connect(mSoloBtn, &QPushButton::clicked, this, [this](bool checked) {
        if (!mUpdatingUi)
            emit soloToggled(mTrackId, checked);
    });

    msRow->addWidget(mMuteBtn);
    msRow->addWidget(mSoloBtn);
    root->addLayout(msRow);

    // Per-Design-synth MIDI controller input selector (shown only for Design tracks)
    mMidiInCombo = new QComboBox;
    mMidiInCombo->setFixedHeight(18);
    mMidiInCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mMidiInCombo->setMinimumContentsLength(6);
    mMidiInCombo->setToolTip(tr("MIDI controller input routed to this Design synthesizer (supports independent multi-controller & multi-synth routing)"));
    mMidiInCombo->setStyleSheet(
        "QComboBox { background: #1c2430; color: #f8c471; border: 1px solid #935116; border-radius: 2px; font-size: 8px; padding: 0 3px; }"
        "QComboBox::drop-down { border: none; width: 12px; }"
        "QComboBox QAbstractItemView { background: #161b22; color: #e6edf3; selection-background-color: #1f618d; font-size: 9px; }");
    mMidiInCombo->setVisible(false);
    connect(mMidiInCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi && idx >= 0) {
            emit selectedRequested(mTrackId);
            emit midiSourceChanged(mTrackId, mMidiInCombo->itemData(idx).toString());
        }
    });
    root->addWidget(mMidiInCombo);

    // Dedicated Fade Out & Stop button
    mFadeOutBtn = new QPushButton(tr("Fade Out"));
    mFadeOutBtn->setFixedHeight(18);
    mFadeOutBtn->setToolTip(tr("Fade out and stop this voice (1.5s)"));
    mFadeOutBtn->setStyleSheet(
        "QPushButton { background: #3b1e22; color: #f5b7b1; border: 1px solid #78281f; border-radius: 3px; font-size: 9px; font-weight: bold; }"
        "QPushButton:hover { background: #c0392b; color: #ffffff; border-color: #e74c3c; }");
    connect(mFadeOutBtn, &QPushButton::clicked, this, [this]() {
        emit stopTrackRequested(mTrackId);
    });
    root->addWidget(mFadeOutBtn);
}

void MixerChannelStrip::syncFromState(const PerfTrackState& state, bool selected) {
    mUpdatingUi = true;
    mBadgeLabel->setText(state.originBadge);
    mBadgeLabel->setStyleSheet(QString("QLabel { font-size: 8px; font-weight: bold; color: #fff; background: %1; border-radius: 2px; padding: 0 5px; }")
                                   .arg(badgeColor(state.originBadge).name()));

    QString fullTitle = state.displayName();
    QString elided = fontMetrics().elidedText(fullTitle, Qt::ElideRight, 104);
    mNameLabel->setText(elided);
    setToolTip(QString("%1 (%2, bus %3, %4 ch)")
                   .arg(fullTitle, state.kind)
                   .arg(state.busIndex)
                   .arg(state.numChannels));

    mFxBtns[0]->setChecked(state.filterEnabled);
    mFxBtns[1]->setChecked(state.distEnabled);
    mFxBtns[2]->setChecked(state.compEnabled);
    mFxBtns[3]->setChecked(state.delayEnabled);
    mFxBtns[4]->setChecked(state.revEnabled);
    mFxBtns[5]->setChecked(state.stutterEnabled);
    mFxBtns[6]->setChecked(state.spectralEnabled);
    mFxBtns[7]->setChecked(state.pitchEnabled);
    mFxBtns[8]->setChecked(state.gateEnabled);
    mFxBtns[9]->setChecked(state.resonEnabled);
    bool stereoOk = (state.numChannels >= 2);
    for (int i = 0; i < 10; ++i)
        mFxBtns[i]->setEnabled(stereoOk);

    mPanKnob->setValue(state.pan, false);
    mPanKnob->setEnabled(stereoOk);
    mFader->setValue(static_cast<int>(std::round(state.volumeDb * 10.0f)));
    mDbLabel->setText(formatDb(state.volumeDb) + " dB");
    mMuteBtn->setChecked(state.muted);
    mSoloBtn->setChecked(state.soloed);

    const bool isDesignTrack = (state.kind == QStringLiteral("design")
                                || state.originBadge == QStringLiteral("DSN")
                                || state.id == QStringLiteral("ndef:subtractiveDesign"));
    if (mMidiInCombo) {
        mMidiInCombo->setVisible(isDesignTrack);
        if (isDesignTrack) {
            int idx = mMidiInCombo->findData(state.midiSpec);
            if (idx >= 0 && mMidiInCombo->currentIndex() != idx) {
                mMidiInCombo->setCurrentIndex(idx);
            }
        }
    }
    if (isDesignTrack) {
        mFadeOutBtn->setText(tr("Clear Synth"));
        mFadeOutBtn->setToolTip(tr("Clear Design synthesizer: close GUI window, free MIDIdefs, synths, groups, and buses to free system resources"));
        mFadeOutBtn->setStyleSheet(
            "QPushButton { background: #442214; color: #ffab70; border: 1px solid #b5542c; border-radius: 3px; font-size: 9px; font-weight: bold; }"
            "QPushButton:hover { background: #d35400; color: #ffffff; border-color: #f39c12; }");
    } else if (state.kind == QStringLiteral("voice")) {
        mFadeOutBtn->setText(tr("Voice Off"));
        mFadeOutBtn->setToolTip(tr("Turn off the live Performer Voice output track"));
        mFadeOutBtn->setStyleSheet(
            "QPushButton { background: #143631; color: #76d7c4; border: 1px solid #16a085; border-radius: 3px; font-size: 9px; font-weight: bold; }"
            "QPushButton:hover { background: #16a085; color: #ffffff; border-color: #48c9b0; }");
    } else {
        mFadeOutBtn->setText(tr("Fade Out"));
        mFadeOutBtn->setToolTip(tr("Fade out and stop this voice (1.5s)"));
        mFadeOutBtn->setStyleSheet(
            "QPushButton { background: #3b1e22; color: #f5b7b1; border: 1px solid #78281f; border-radius: 3px; font-size: 9px; font-weight: bold; }"
            "QPushButton:hover { background: #c0392b; color: #ffffff; border-color: #e74c3c; }");
    }

    mNameLabel->setStyleSheet(selected
                                  ? "QLabel { background: #0284c7; color: #ffffff; border-radius: 2px; padding: 1px 4px; font-size: 10px; font-weight: bold; }"
                                  : "QLabel { background: transparent; color: #cfd8e3; font-size: 10px; font-weight: bold; }");

    setStyleSheet(selected
                      ? "MixerChannelStrip { background-color: #1c324a; border: 2px solid #38bdf8; border-radius: 4px; }"
                      : "MixerChannelStrip { background-color: #161b22; border: 1px solid #2b3440; border-radius: 4px; }");
    mUpdatingUi = false;
}

static void populatePerfMidiCombo(QComboBox* combo, const QList<QPair<QString, QString>>& items, const QString& currentSpec) {
    if (!combo)
        return;
    combo->blockSignals(true);
    combo->clear();
    bool hasAuto = false;
    bool hasOmni = false;
    for (const auto& it : items) {
        combo->addItem(it.first, it.second);
        if (it.second == QStringLiteral("auto")) hasAuto = true;
        if (it.second == QStringLiteral("omni")) hasOmni = true;
    }
    if (!hasAuto)
        combo->insertItem(0, QObject::tr("Auto"), QStringLiteral("auto"));
    if (!hasOmni)
        combo->addItem(QObject::tr("All (Omni)"), QStringLiteral("omni"));
    combo->addItem(QObject::tr("None (Off)"), QStringLiteral("none"));

    const QString targetSpec = currentSpec.isEmpty() ? QStringLiteral("auto") : currentSpec;
    int idx = combo->findData(targetSpec);
    if (idx < 0) idx = 0;
    combo->setCurrentIndex(idx);
    combo->blockSignals(false);
}

void MixerChannelStrip::setMidiSources(const QList<QPair<QString, QString>>& items, const QString& currentSpec) {
    populatePerfMidiCombo(mMidiInCombo, items, currentSpec);
}

void MixerChannelStrip::updateMeters(float peakL, float rmsL, float peakR, float rmsR, bool clipped) {
    mMeter->setLevels(peakL, rmsL, peakR, rmsR, clipped);
}

void MixerChannelStrip::mousePressEvent(QMouseEvent* e) {
    if (e->button() == Qt::LeftButton)
        emit selectedRequested(mTrackId);
    QFrame::mousePressEvent(e);
}

bool MixerChannelStrip::eventFilter(QObject* obj, QEvent* ev) {
    if (obj == mFader && ev->type() == QEvent::MouseButtonDblClick) {
        mFader->setValue(0);
        return true;
    }
    return QFrame::eventFilter(obj, ev);
}

// ============================================================================
// MixerFxInspector
// ============================================================================

MixerFxInspector::MixerFxInspector(QWidget* parent): QWidget(parent) {
    setMinimumWidth(190);
    QVBoxLayout* root = new QVBoxLayout(this);
    root->setContentsMargins(4, 2, 4, 2);
    root->setSpacing(3);

    QHBoxLayout* hdrRow = new QHBoxLayout;
    hdrRow->setContentsMargins(0, 0, 0, 0);
    hdrRow->setSpacing(6);

    mHeaderLabel = new QLabel(tr("Track FX Inspector — No Track Selected"));
    mHeaderLabel->setSizePolicy(QSizePolicy::Ignored, QSizePolicy::Preferred);
    mHeaderLabel->setStyleSheet("QLabel { color: #d6eaf8; font-size: 10px; font-weight: bold; }");
    hdrRow->addWidget(mHeaderLabel, 1);

    mMidiInLabel = new QLabel(tr("MIDI In:"));
    mMidiInLabel->setStyleSheet("QLabel { color: #f8c471; font-size: 9px; font-weight: bold; }");
    mMidiInLabel->setVisible(false);
    hdrRow->addWidget(mMidiInLabel);

    mMidiInCombo = new QComboBox;
    mMidiInCombo->setFixedHeight(20);
    mMidiInCombo->setMinimumContentsLength(12);
    mMidiInCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mMidiInCombo->setToolTip(tr("MIDI controller routed to this Design synthesizer"));
    mMidiInCombo->setStyleSheet(
        "QComboBox { background: #1c2430; color: #f8c471; border: 1px solid #935116; border-radius: 3px; font-size: 9px; padding: 0 5px; }"
        "QComboBox QAbstractItemView { background: #161b22; color: #e6edf3; selection-background-color: #1f618d; font-size: 9px; }");
    mMidiInCombo->setVisible(false);
    connect(mMidiInCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi && !mTrackId.isEmpty() && idx >= 0) {
            emit midiSourceChanged(mTrackId, mMidiInCombo->itemData(idx).toString());
        }
    });
    hdrRow->addWidget(mMidiInCombo);

    root->addLayout(hdrRow);

    mEmptyLabel = new QLabel(tr("Click a channel strip to inspect its Core FX (Filter, Distortion, Compressor, Delay, Reverb) and Creative Performance FX (Stutter, Spectral, Pitch/Shimmer, Gate/Mod, Resonator)."));
    mEmptyLabel->setWordWrap(true);
    mEmptyLabel->setAlignment(Qt::AlignCenter);
    mEmptyLabel->setStyleSheet("QLabel { color: #7f8c8d; font-size: 10px; padding: 12px; }");
    root->addWidget(mEmptyLabel, 1);

    mFxTabs = new QTabWidget;
    mFxTabs->setDocumentMode(true);
    mFxTabs->setStyleSheet(
        "QTabWidget::pane { border: none; background: transparent; }"
        "QTabBar::tab { background: #161b22; color: #8b949e; padding: 2px 10px; margin-right: 3px; border-top-left-radius: 3px; border-top-right-radius: 3px; font-size: 9px; font-weight: bold; }"
        "QTabBar::tab:selected { background: #1f618d; color: #ffffff; }");

    auto makeScrollTab = [&](QWidget*& containerOut, const QList<QWidget*>& cards) -> QScrollArea* {
        QScrollArea* sa = new QScrollArea;
        sa->setWidgetResizable(true);
        sa->setFrameShape(QFrame::NoFrame);
        sa->setHorizontalScrollBarPolicy(Qt::ScrollBarAsNeeded);
        sa->setVerticalScrollBarPolicy(Qt::ScrollBarAsNeeded);
        sa->setStyleSheet("QScrollArea { background: transparent; border: none; }");
        containerOut = new QWidget;
        containerOut->setStyleSheet("QWidget { background: transparent; }");
        QHBoxLayout* row = new QHBoxLayout(containerOut);
        row->setContentsMargins(0, 3, 0, 0);
        row->setSpacing(6);
        for (QWidget* c : cards)
            row->addWidget(c);
        row->addStretch(1);
        sa->setWidget(containerOut);
        return sa;
    };

    mFxTabs->addTab(
        makeScrollTab(mCoreContainer, { createFilterCard(), createDistCard(), createCompCard(), createDelayCard(), createRevCard() }),
        tr("Core FX (5)"));
    mFxTabs->addTab(
        makeScrollTab(mCreativeContainer, { createStutterCard(), createSpectralCard(), createPitchCard(), createGateCard(), createResonCard() }),
        tr("Creative FX (5)"));

    mFxTabs->setVisible(false);
    root->addWidget(mFxTabs, 1);
}

void MixerFxInspector::setMidiSources(const QList<QPair<QString, QString>>& items, const QString& currentSpec) {
    populatePerfMidiCombo(mMidiInCombo, items, currentSpec);
}

void MixerFxInspector::showCreativeTab(bool creative) {
    if (mFxTabs)
        mFxTabs->setCurrentIndex(creative ? 1 : 0);
}

static QFrame* makeFxCardFrame(const QString& title, const QColor& accent,
                               QPushButton*& outEnableBtn, std::function<void()> onReset,
                               QGridLayout*& outKnobGrid) {
    QFrame* card = new QFrame;
    card->setFixedWidth(174);
    card->setStyleSheet("QFrame { background-color: #161b22; border: 1px solid #2b3440; border-radius: 4px; }");
    QVBoxLayout* v = new QVBoxLayout(card);
    v->setContentsMargins(6, 4, 6, 5);
    v->setSpacing(4);

    QHBoxLayout* hdr = new QHBoxLayout;
    hdr->setContentsMargins(0, 0, 0, 0);
    hdr->setSpacing(4);

    outEnableBtn = new QPushButton(QStringLiteral("ON"));
    outEnableBtn->setCheckable(true);
    outEnableBtn->setFixedSize(26, 16);
    outEnableBtn->setStyleSheet(
        QString("QPushButton { background: #21262d; color: #7f8c8d; border: 1px solid #30363d; border-radius: 2px; font-size: 8px; font-weight: bold; }"
                "QPushButton:checked { background: %1; color: #111; border-color: %1; }")
            .arg(accent.name()));
    hdr->addWidget(outEnableBtn);

    QLabel* titleLbl = new QLabel(title);
    titleLbl->setStyleSheet("QLabel { color: #e6edf3; font-size: 10px; font-weight: bold; border: none; }");
    hdr->addWidget(titleLbl);
    hdr->addStretch();

    QPushButton* rstBtn = new QPushButton(QStringLiteral("Rst"));
    rstBtn->setFixedSize(24, 16);
    rstBtn->setToolTip(QString("Reset %1 parameters").arg(title));
    rstBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 2px; font-size: 8px; }"
        "QPushButton:hover { color: #fff; }");
    QObject::connect(rstBtn, &QPushButton::clicked, onReset);
    hdr->addWidget(rstBtn);
    v->addLayout(hdr);

    outKnobGrid = new QGridLayout;
    outKnobGrid->setContentsMargins(0, 2, 0, 0);
    outKnobGrid->setHorizontalSpacing(4);
    outKnobGrid->setVerticalSpacing(6);
    v->addLayout(outKnobGrid, 1);
    return card;
}

QWidget* MixerFxInspector::createFilterCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Filter"), QColor(0x1abc9c), mFilterEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("filter"));
    }, grid);

    connect(mFilterEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("filter"), on);
    });

    QWidget* modeCell = new QWidget;
    QVBoxLayout* modeCol = new QVBoxLayout(modeCell);
    modeCol->setContentsMargins(0, 0, 0, 0);
    modeCol->setSpacing(2);
    mFilterModeCombo = new QComboBox;
    mFilterModeCombo->addItems({ tr("LPF"), tr("HPF"), tr("BPF"), tr("Notch") });
    mFilterModeCombo->setFixedWidth(50);
    mFilterModeCombo->setStyleSheet("QComboBox { background: #0d1117; color: #e6edf3; border: 1px solid #30363d; font-size: 9px; padding: 1px 2px; }");
    connect(mFilterModeCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("filter"), QStringLiteral("mode"), static_cast<float>(idx));
    });
    QLabel* mLbl = new QLabel(tr("Type"));
    mLbl->setAlignment(Qt::AlignCenter);
    mLbl->setStyleSheet("QLabel { color: #85929e; font-size: 8px; border: none; }");
    modeCol->addStretch();
    modeCol->addWidget(mFilterModeCombo);
    modeCol->addWidget(mLbl);
    modeCol->addStretch();

    mFilterFreqKnob = new MixerRotaryKnob(tr("Cutoff"), 20.0f, 18000.0f, 2400.0f, true, QColor(0x1abc9c));
    mFilterFreqKnob->setFormatter([](float v) { return v >= 1000 ? QString("%1k").arg(v / 1000.0f, 0, 'f', 1) : QString("%1").arg(static_cast<int>(v)); });
    connect(mFilterFreqKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("filter"), QStringLiteral("freq"), v);
    });

    mFilterResKnob = new MixerRotaryKnob(tr("Res"), 0.0f, 0.94f, 0.25f, false, QColor(0x1abc9c));
    mFilterResKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mFilterResKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("filter"), QStringLiteral("res"), v);
    });

    mFilterDriveKnob = new MixerRotaryKnob(tr("Drive"), 1.0f, 4.0f, 1.0f, false, QColor(0x1abc9c));
    mFilterDriveKnob->setFormatter([](float v) { return QString("%1x").arg(v, 0, 'f', 1); });
    connect(mFilterDriveKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("filter"), QStringLiteral("drive"), v);
    });

    mFilterMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 1.0f, false, QColor(0x1abc9c));
    mFilterMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mFilterMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("filter"), QStringLiteral("mix"), v);
    });

    // 2 rows of knobs/controls
    grid->addWidget(modeCell, 0, 0, Qt::AlignCenter);
    grid->addWidget(mFilterFreqKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mFilterResKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mFilterDriveKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mFilterMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createDistCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Distortion"), QColor(0xe67e22), mDistEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("dist"));
    }, grid);

    connect(mDistEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("dist"), on);
    });

    QWidget* modeCell = new QWidget;
    QVBoxLayout* modeCol = new QVBoxLayout(modeCell);
    modeCol->setContentsMargins(0, 0, 0, 0);
    modeCol->setSpacing(2);
    mDistModeCombo = new QComboBox;
    mDistModeCombo->addItems({ tr("Tube"), tr("Hard"), tr("Fold"), tr("Crush") });
    mDistModeCombo->setFixedWidth(50);
    mDistModeCombo->setStyleSheet("QComboBox { background: #0d1117; color: #e6edf3; border: 1px solid #30363d; font-size: 9px; padding: 1px 2px; }");
    connect(mDistModeCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("dist"), QStringLiteral("mode"), static_cast<float>(idx));
    });
    QLabel* mLbl = new QLabel(tr("Mode"));
    mLbl->setAlignment(Qt::AlignCenter);
    mLbl->setStyleSheet("QLabel { color: #85929e; font-size: 8px; border: none; }");
    modeCol->addStretch();
    modeCol->addWidget(mDistModeCombo);
    modeCol->addWidget(mLbl);
    modeCol->addStretch();

    mDistDriveKnob = new MixerRotaryKnob(tr("Drive"), 1.0f, 25.0f, 3.0f, true, QColor(0xe67e22));
    mDistDriveKnob->setFormatter([](float v) { return QString("%1x").arg(v, 0, 'f', 1); });
    connect(mDistDriveKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("dist"), QStringLiteral("drive"), v);
    });

    mDistToneKnob = new MixerRotaryKnob(tr("Tone"), 400.0f, 16000.0f, 6000.0f, true, QColor(0xe67e22));
    mDistToneKnob->setFormatter([](float v) { return v >= 1000 ? QString("%1k").arg(v / 1000.0f, 0, 'f', 1) : QString("%1").arg(static_cast<int>(v)); });
    connect(mDistToneKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("dist"), QStringLiteral("tone"), v);
    });

    mDistMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 0.5f, false, QColor(0xe67e22));
    mDistMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mDistMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("dist"), QStringLiteral("mix"), v);
    });

    mDistGainKnob = new MixerRotaryKnob(tr("Out"), -18.0f, 6.0f, 0.0f, false, QColor(0xe67e22));
    mDistGainKnob->setBipolar(true);
    mDistGainKnob->setFormatter([](float v) { return QString("%1dB").arg(v, 0, 'f', 0); });
    connect(mDistGainKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("dist"), QStringLiteral("outGain"), v);
    });

    // 2 rows
    grid->addWidget(modeCell, 0, 0, Qt::AlignCenter);
    grid->addWidget(mDistDriveKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mDistToneKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mDistMixKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mDistGainKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createCompCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Compressor"), QColor(0x5dade2), mCompEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("comp"));
    }, grid);

    connect(mCompEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("comp"), on);
    });

    mCompThreshKnob = new MixerRotaryKnob(tr("Thresh"), -40.0f, 0.0f, -18.0f, false, QColor(0x5dade2));
    mCompThreshKnob->setFormatter([](float v) { return QString("%1dB").arg(v, 0, 'f', 0); });
    connect(mCompThreshKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("comp"), QStringLiteral("thresh"), v);
    });

    mCompRatioKnob = new MixerRotaryKnob(tr("Ratio"), 1.0f, 20.0f, 4.0f, true, QColor(0x5dade2));
    mCompRatioKnob->setFormatter([](float v) { return QString("%1:1").arg(v, 0, 'f', 1); });
    connect(mCompRatioKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("comp"), QStringLiteral("ratio"), v);
    });

    mCompAtkKnob = new MixerRotaryKnob(tr("Atk"), 1.0f, 200.0f, 10.0f, true, QColor(0x5dade2));
    mCompAtkKnob->setFormatter([](float v) { return QString("%1ms").arg(static_cast<int>(v)); });
    connect(mCompAtkKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("comp"), QStringLiteral("attack"), v);
    });

    mCompRelKnob = new MixerRotaryKnob(tr("Rel"), 20.0f, 1000.0f, 150.0f, true, QColor(0x5dade2));
    mCompRelKnob->setFormatter([](float v) { return QString("%1ms").arg(static_cast<int>(v)); });
    connect(mCompRelKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("comp"), QStringLiteral("release"), v);
    });

    mCompMakeupKnob = new MixerRotaryKnob(tr("Gain"), 0.0f, 24.0f, 0.0f, false, QColor(0x5dade2));
    mCompMakeupKnob->setFormatter([](float v) { return QString("+%1").arg(v, 0, 'f', 1); });
    connect(mCompMakeupKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("comp"), QStringLiteral("makeup"), v);
    });

    mCompMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 1.0f, false, QColor(0x5dade2));
    mCompMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mCompMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("comp"), QStringLiteral("mix"), v);
    });

    // 2 rows of 3 knobs
    grid->addWidget(mCompThreshKnob, 0, 0, Qt::AlignCenter);
    grid->addWidget(mCompRatioKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mCompAtkKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mCompRelKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mCompMakeupKnob, 1, 1, Qt::AlignCenter);
    grid->addWidget(mCompMixKnob, 1, 2, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createDelayCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Delay"), QColor(0x2ecc71), mDelayEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("delay"));
    }, grid);

    connect(mDelayEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("delay"), on);
    });

    mDelayTimeKnob = new MixerRotaryKnob(tr("Time"), 20.0f, 1500.0f, 350.0f, true, QColor(0x2ecc71));
    mDelayTimeKnob->setFormatter([](float v) { return v >= 1000 ? QString("%1s").arg(v / 1000.0f, 0, 'f', 2) : QString("%1ms").arg(static_cast<int>(v)); });
    connect(mDelayTimeKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("delay"), QStringLiteral("time"), v);
    });

    mDelayFbKnob = new MixerRotaryKnob(tr("Fdbk"), 0.0f, 0.92f, 0.40f, false, QColor(0x2ecc71));
    mDelayFbKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mDelayFbKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("delay"), QStringLiteral("feedback"), v);
    });

    mDelayDampKnob = new MixerRotaryKnob(tr("Damp"), 500.0f, 16000.0f, 4500.0f, true, QColor(0x2ecc71));
    mDelayDampKnob->setFormatter([](float v) { return v >= 1000 ? QString("%1k").arg(v / 1000.0f, 0, 'f', 1) : QString("%1").arg(static_cast<int>(v)); });
    connect(mDelayDampKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("delay"), QStringLiteral("damp"), v);
    });

    mDelaySpreadKnob = new MixerRotaryKnob(tr("Ping"), 0.0f, 1.0f, 0.35f, false, QColor(0x2ecc71));
    mDelaySpreadKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mDelaySpreadKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("delay"), QStringLiteral("spread"), v);
    });

    mDelayMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 0.30f, false, QColor(0x2ecc71));
    mDelayMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mDelayMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("delay"), QStringLiteral("mix"), v);
    });

    // 2 rows (3 + 2)
    grid->addWidget(mDelayTimeKnob, 0, 0, Qt::AlignCenter);
    grid->addWidget(mDelayFbKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mDelayDampKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mDelaySpreadKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mDelayMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createRevCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Reverb"), QColor(0xaf7ac5), mRevEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("reverb"));
    }, grid);

    connect(mRevEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("reverb"), on);
    });

    mRevRoomKnob = new MixerRotaryKnob(tr("Size"), 0.0f, 1.0f, 0.65f, false, QColor(0xaf7ac5));
    mRevRoomKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mRevRoomKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reverb"), QStringLiteral("room"), v);
    });

    mRevDampKnob = new MixerRotaryKnob(tr("Damp"), 0.0f, 1.0f, 0.40f, false, QColor(0xaf7ac5));
    mRevDampKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mRevDampKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reverb"), QStringLiteral("damp"), v);
    });

    mRevPreKnob = new MixerRotaryKnob(tr("Pre"), 0.0f, 150.0f, 15.0f, false, QColor(0xaf7ac5));
    mRevPreKnob->setFormatter([](float v) { return QString("%1ms").arg(static_cast<int>(v)); });
    connect(mRevPreKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reverb"), QStringLiteral("preDelay"), v);
    });

    mRevLowCutKnob = new MixerRotaryKnob(tr("LoCut"), 20.0f, 800.0f, 120.0f, true, QColor(0xaf7ac5));
    mRevLowCutKnob->setFormatter([](float v) { return QString("%1Hz").arg(static_cast<int>(v)); });
    connect(mRevLowCutKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reverb"), QStringLiteral("lowCut"), v);
    });

    mRevMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 0.30f, false, QColor(0xaf7ac5));
    mRevMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mRevMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reverb"), QStringLiteral("mix"), v);
    });

    // 2 rows (3 + 2)
    grid->addWidget(mRevRoomKnob, 0, 0, Qt::AlignCenter);
    grid->addWidget(mRevDampKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mRevPreKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mRevLowCutKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mRevMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createStutterCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Stutter / Loop"), QColor(0xe84393), mStutterEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("stutter"));
    }, grid);

    connect(mStutterEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("stutter"), on);
    });

    QWidget* holdCell = new QWidget;
    QVBoxLayout* holdCol = new QVBoxLayout(holdCell);
    holdCol->setContentsMargins(0, 0, 0, 0);
    holdCol->setSpacing(2);
    mStutterHoldBtn = new QPushButton(tr("HOLD"));
    mStutterHoldBtn->setCheckable(true);
    mStutterHoldBtn->setFixedSize(48, 24);
    mStutterHoldBtn->setToolTip(tr("Capture and loop current audio slice"));
    mStutterHoldBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #e84393; border: 1px solid #e84393; border-radius: 3px; font-size: 9px; font-weight: bold; }"
        "QPushButton:checked { background: #e84393; color: #111; }");
    connect(mStutterHoldBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("stutter"), QStringLiteral("hold"), on ? 1.0f : 0.0f);
    });
    QLabel* hLbl = new QLabel(tr("Grab"));
    hLbl->setAlignment(Qt::AlignCenter);
    hLbl->setStyleSheet("QLabel { color: #85929e; font-size: 8px; border: none; }");
    holdCol->addStretch();
    holdCol->addWidget(mStutterHoldBtn);
    holdCol->addWidget(hLbl);
    holdCol->addStretch();

    mStutterSliceKnob = new MixerRotaryKnob(tr("Slice"), 20.0f, 500.0f, 125.0f, true, QColor(0xe84393));
    mStutterSliceKnob->setFormatter([](float v) { return QString("%1ms").arg(static_cast<int>(v)); });
    connect(mStutterSliceKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("stutter"), QStringLiteral("slice"), v);
    });

    mStutterRateKnob = new MixerRotaryKnob(tr("Rate"), -2.0f, 2.0f, 1.0f, false, QColor(0xe84393));
    mStutterRateKnob->setBipolar(true);
    mStutterRateKnob->setFormatter([](float v) { return QString("%1x").arg(v, 0, 'f', 1); });
    connect(mStutterRateKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("stutter"), QStringLiteral("rate"), v);
    });

    mStutterJitterKnob = new MixerRotaryKnob(tr("Jit"), 0.0f, 1.0f, 0.0f, false, QColor(0xe84393));
    mStutterJitterKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mStutterJitterKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("stutter"), QStringLiteral("jitter"), v);
    });

    mStutterMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 1.0f, false, QColor(0xe84393));
    mStutterMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mStutterMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("stutter"), QStringLiteral("mix"), v);
    });

    grid->addWidget(holdCell, 0, 0, Qt::AlignCenter);
    grid->addWidget(mStutterSliceKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mStutterRateKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mStutterJitterKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mStutterMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createSpectralCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Spectral Freeze"), QColor(0x00cec9), mSpectralEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("spectral"));
    }, grid);

    connect(mSpectralEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("spectral"), on);
    });

    QWidget* frzCell = new QWidget;
    QVBoxLayout* frzCol = new QVBoxLayout(frzCell);
    frzCol->setContentsMargins(0, 0, 0, 0);
    frzCol->setSpacing(2);
    mSpectralFreezeBtn = new QPushButton(tr("FRZ"));
    mSpectralFreezeBtn->setCheckable(true);
    mSpectralFreezeBtn->setFixedSize(48, 24);
    mSpectralFreezeBtn->setToolTip(tr("Freeze FFT spectral magnitudes into infinite drone"));
    mSpectralFreezeBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #00cec9; border: 1px solid #00cec9; border-radius: 3px; font-size: 9px; font-weight: bold; }"
        "QPushButton:checked { background: #00cec9; color: #111; }");
    connect(mSpectralFreezeBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("spectral"), QStringLiteral("freeze"), on ? 1.0f : 0.0f);
    });
    QLabel* fLbl = new QLabel(tr("Lock"));
    fLbl->setAlignment(Qt::AlignCenter);
    fLbl->setStyleSheet("QLabel { color: #85929e; font-size: 8px; border: none; }");
    frzCol->addStretch();
    frzCol->addWidget(mSpectralFreezeBtn);
    frzCol->addWidget(fLbl);
    frzCol->addStretch();

    mSpectralSmearKnob = new MixerRotaryKnob(tr("Smear"), 0.0f, 1.0f, 0.25f, false, QColor(0x00cec9));
    mSpectralSmearKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mSpectralSmearKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("spectral"), QStringLiteral("smear"), v);
    });

    mSpectralScrambleKnob = new MixerRotaryKnob(tr("Scrm"), 0.0f, 1.0f, 0.0f, false, QColor(0x00cec9));
    mSpectralScrambleKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mSpectralScrambleKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("spectral"), QStringLiteral("scramble"), v);
    });

    mSpectralToneKnob = new MixerRotaryKnob(tr("Tone"), 500.0f, 16000.0f, 8000.0f, true, QColor(0x00cec9));
    mSpectralToneKnob->setFormatter([](float v) { return v >= 1000 ? QString("%1k").arg(v / 1000.0f, 0, 'f', 1) : QString("%1").arg(static_cast<int>(v)); });
    connect(mSpectralToneKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("spectral"), QStringLiteral("tone"), v);
    });

    mSpectralMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 0.60f, false, QColor(0x00cec9));
    mSpectralMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mSpectralMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("spectral"), QStringLiteral("mix"), v);
    });

    grid->addWidget(frzCell, 0, 0, Qt::AlignCenter);
    grid->addWidget(mSpectralSmearKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mSpectralScrambleKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mSpectralToneKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mSpectralMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createPitchCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Pitch / Shimmer"), QColor(0xfdcb6e), mPitchEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("pitch"));
    }, grid);

    connect(mPitchEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("pitch"), on);
    });

    mPitchSemisKnob = new MixerRotaryKnob(tr("Semi"), -24.0f, 24.0f, 12.0f, false, QColor(0xfdcb6e));
    mPitchSemisKnob->setBipolar(true);
    mPitchSemisKnob->setFormatter([](float v) {
        int s = static_cast<int>(std::round(v));
        return QString("%1%2st").arg(s > 0 ? "+" : "").arg(s);
    });
    connect(mPitchSemisKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("pitch"), QStringLiteral("semis"), std::round(v));
    });

    mPitchFreqKnob = new MixerRotaryKnob(tr("Bode"), -450.0f, 450.0f, 0.0f, false, QColor(0xfdcb6e));
    mPitchFreqKnob->setBipolar(true);
    mPitchFreqKnob->setFormatter([](float v) { return QString("%1Hz").arg(static_cast<int>(std::round(v))); });
    connect(mPitchFreqKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("pitch"), QStringLiteral("freqShift"), v);
    });

    mPitchDispKnob = new MixerRotaryKnob(tr("Disp"), 0.0f, 1.0f, 0.10f, false, QColor(0xfdcb6e));
    mPitchDispKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mPitchDispKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("pitch"), QStringLiteral("disp"), v);
    });

    mPitchFbKnob = new MixerRotaryKnob(tr("Shim"), 0.0f, 0.65f, 0.25f, false, QColor(0xfdcb6e));
    mPitchFbKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mPitchFbKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("pitch"), QStringLiteral("feedback"), v);
    });

    mPitchMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 0.40f, false, QColor(0xfdcb6e));
    mPitchMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mPitchMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("pitch"), QStringLiteral("mix"), v);
    });

    grid->addWidget(mPitchSemisKnob, 0, 0, Qt::AlignCenter);
    grid->addWidget(mPitchFreqKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mPitchDispKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mPitchFbKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mPitchMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createGateCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Gate / Mod"), QColor(0xa3cb38), mGateEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("gate"));
    }, grid);

    connect(mGateEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("gate"), on);
    });

    QWidget* modeCell = new QWidget;
    QVBoxLayout* modeCol = new QVBoxLayout(modeCell);
    modeCol->setContentsMargins(0, 0, 0, 0);
    modeCol->setSpacing(2);
    mGateModeCombo = new QComboBox;
    mGateModeCombo->addItems({ tr("Gate"), tr("Trem"), tr("Pan"), tr("Ring") });
    mGateModeCombo->setFixedWidth(50);
    mGateModeCombo->setStyleSheet("QComboBox { background: #0d1117; color: #e6edf3; border: 1px solid #30363d; font-size: 9px; padding: 1px 2px; }");
    connect(mGateModeCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("gate"), QStringLiteral("mode"), static_cast<float>(idx));
    });
    QLabel* mLbl = new QLabel(tr("Mode"));
    mLbl->setAlignment(Qt::AlignCenter);
    mLbl->setStyleSheet("QLabel { color: #85929e; font-size: 8px; border: none; }");
    modeCol->addStretch();
    modeCol->addWidget(mGateModeCombo);
    modeCol->addWidget(mLbl);
    modeCol->addStretch();

    mGateRateKnob = new MixerRotaryKnob(tr("Rate"), 0.25f, 24.0f, 4.0f, true, QColor(0xa3cb38));
    mGateRateKnob->setFormatter([](float v) { return QString("%1Hz").arg(v, 0, 'f', 1); });
    connect(mGateRateKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("gate"), QStringLiteral("rate"), v);
    });

    mGateDepthKnob = new MixerRotaryKnob(tr("Depth"), 0.0f, 1.0f, 0.80f, false, QColor(0xa3cb38));
    mGateDepthKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mGateDepthKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("gate"), QStringLiteral("depth"), v);
    });

    mGateDutyKnob = new MixerRotaryKnob(tr("Duty"), 0.10f, 0.90f, 0.50f, false, QColor(0xa3cb38));
    mGateDutyKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mGateDutyKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("gate"), QStringLiteral("duty"), v);
    });

    mGateChaosKnob = new MixerRotaryKnob(tr("Chaos"), 0.0f, 1.0f, 0.0f, false, QColor(0xa3cb38));
    mGateChaosKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mGateChaosKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("gate"), QStringLiteral("chaos"), v);
    });

    grid->addWidget(modeCell, 0, 0, Qt::AlignCenter);
    grid->addWidget(mGateRateKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mGateDepthKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mGateDutyKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mGateChaosKnob, 1, 1, Qt::AlignCenter);
    return card;
}

QWidget* MixerFxInspector::createResonCard() {
    QGridLayout* grid = nullptr;
    QFrame* card = makeFxCardFrame(tr("Resonator"), QColor(0xff7675), mResonEnableBtn, [this]() {
        if (!mTrackId.isEmpty())
            emit fxResetRequested(mTrackId, QStringLiteral("reson"));
    }, grid);

    connect(mResonEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxToggleRequested(mTrackId, QStringLiteral("reson"), on);
    });

    QWidget* modeCell = new QWidget;
    QVBoxLayout* modeCol = new QVBoxLayout(modeCell);
    modeCol->setContentsMargins(0, 0, 0, 0);
    modeCol->setSpacing(2);
    mResonModeCombo = new QComboBox;
    mResonModeCombo->addItems({ tr("Minor"), tr("Major"), tr("5ths"), tr("Metal") });
    mResonModeCombo->setFixedWidth(50);
    mResonModeCombo->setStyleSheet("QComboBox { background: #0d1117; color: #e6edf3; border: 1px solid #30363d; font-size: 9px; padding: 1px 2px; }");
    connect(mResonModeCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reson"), QStringLiteral("mode"), static_cast<float>(idx));
    });
    QLabel* mLbl = new QLabel(tr("Chord"));
    mLbl->setAlignment(Qt::AlignCenter);
    mLbl->setStyleSheet("QLabel { color: #85929e; font-size: 8px; border: none; }");
    modeCol->addStretch();
    modeCol->addWidget(mResonModeCombo);
    modeCol->addWidget(mLbl);
    modeCol->addStretch();

    mResonPitchKnob = new MixerRotaryKnob(tr("Note"), 36.0f, 84.0f, 57.0f, false, QColor(0xff7675));
    mResonPitchKnob->setFormatter([](float v) { return midiNoteName(v); });
    connect(mResonPitchKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reson"), QStringLiteral("pitch"), std::round(v));
    });

    mResonDecayKnob = new MixerRotaryKnob(tr("Decay"), 0.05f, 3.0f, 0.60f, true, QColor(0xff7675));
    mResonDecayKnob->setFormatter([](float v) { return QString("%1s").arg(v, 0, 'f', 2); });
    connect(mResonDecayKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reson"), QStringLiteral("decay"), v);
    });

    mResonSweepKnob = new MixerRotaryKnob(tr("Sweep"), 0.0f, 1.0f, 0.15f, false, QColor(0xff7675));
    mResonSweepKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mResonSweepKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reson"), QStringLiteral("sweep"), v);
    });

    mResonMixKnob = new MixerRotaryKnob(tr("Mix"), 0.0f, 1.0f, 0.45f, false, QColor(0xff7675));
    mResonMixKnob->setFormatter([](float v) { return QString("%1%").arg(static_cast<int>(v * 100)); });
    connect(mResonMixKnob, &MixerRotaryKnob::valueChanged, this, [this](float v) {
        if (!mUpdatingUi && !mTrackId.isEmpty())
            emit fxParamChanged(mTrackId, QStringLiteral("reson"), QStringLiteral("mix"), v);
    });

    grid->addWidget(modeCell, 0, 0, Qt::AlignCenter);
    grid->addWidget(mResonPitchKnob, 0, 1, Qt::AlignCenter);
    grid->addWidget(mResonDecayKnob, 0, 2, Qt::AlignCenter);
    grid->addWidget(mResonSweepKnob, 1, 0, Qt::AlignCenter);
    grid->addWidget(mResonMixKnob, 1, 1, Qt::AlignCenter);
    return card;
}

void MixerFxInspector::setTrack(const PerfTrackState* state) {
    mUpdatingUi = true;
    if (!state) {
        mTrackId.clear();
        mHeaderLabel->setText(tr("Track FX Inspector — No Track Selected"));
        mHeaderLabel->setStyleSheet("QLabel { color: #8b949e; font-size: 11px; font-weight: bold; }");
        if (mMidiInLabel) mMidiInLabel->setVisible(false);
        if (mMidiInCombo) mMidiInCombo->setVisible(false);
        mFxTabs->setVisible(false);
        mEmptyLabel->setVisible(true);
        mUpdatingUi = false;
        return;
    }

    mTrackId = state->id;
    mHeaderLabel->setText(tr("Track FX — %1 (%2)").arg(state->displayName(), state->originBadge));
    mHeaderLabel->setStyleSheet("QLabel { color: #38bdf8; font-size: 11px; font-weight: bold; }");
    const bool isDesignTrack = (state->kind == QStringLiteral("design")
                                || state->originBadge == QStringLiteral("DSN")
                                || state->id == QStringLiteral("ndef:subtractiveDesign"));
    if (mMidiInLabel) mMidiInLabel->setVisible(isDesignTrack);
    if (mMidiInCombo) {
        mMidiInCombo->setVisible(isDesignTrack);
        if (isDesignTrack) {
            int idx = mMidiInCombo->findData(state->midiSpec);
            if (idx >= 0 && mMidiInCombo->currentIndex() != idx) {
                mMidiInCombo->setCurrentIndex(idx);
            }
        }
    }
    mEmptyLabel->setVisible(false);
    mFxTabs->setVisible(true);
    bool stereoOk = (state->numChannels >= 2);
    mCoreContainer->setEnabled(stereoOk);
    mCreativeContainer->setEnabled(stereoOk);

    mFilterEnableBtn->setChecked(state->filterEnabled);
    mFilterModeCombo->setCurrentIndex(qBound(0, state->filterMode, 3));
    mFilterFreqKnob->setValue(state->filterFreq, false);
    mFilterResKnob->setValue(state->filterRes, false);
    mFilterDriveKnob->setValue(state->filterDrive, false);
    mFilterMixKnob->setValue(state->filterMix, false);

    mDistEnableBtn->setChecked(state->distEnabled);
    mDistModeCombo->setCurrentIndex(qBound(0, state->distMode, 3));
    mDistDriveKnob->setValue(state->distDrive, false);
    mDistToneKnob->setValue(state->distTone, false);
    mDistMixKnob->setValue(state->distMix, false);
    mDistGainKnob->setValue(state->distGainDb, false);

    mCompEnableBtn->setChecked(state->compEnabled);
    mCompThreshKnob->setValue(state->compThresh, false);
    mCompRatioKnob->setValue(state->compRatio, false);
    mCompAtkKnob->setValue(state->compAttackMs, false);
    mCompRelKnob->setValue(state->compReleaseMs, false);
    mCompMakeupKnob->setValue(state->compMakeupDb, false);
    mCompMixKnob->setValue(state->compMix, false);

    mDelayEnableBtn->setChecked(state->delayEnabled);
    mDelayTimeKnob->setValue(state->delayTimeMs, false);
    mDelayFbKnob->setValue(state->delayFeedback, false);
    mDelayDampKnob->setValue(state->delayDampHz, false);
    mDelaySpreadKnob->setValue(state->delaySpread, false);
    mDelayMixKnob->setValue(state->delayMix, false);

    mRevEnableBtn->setChecked(state->revEnabled);
    mRevRoomKnob->setValue(state->revRoom, false);
    mRevDampKnob->setValue(state->revDamp, false);
    mRevPreKnob->setValue(state->revPreDelayMs, false);
    mRevLowCutKnob->setValue(state->revLowCutHz, false);
    mRevMixKnob->setValue(state->revMix, false);

    mStutterEnableBtn->setChecked(state->stutterEnabled);
    mStutterHoldBtn->setChecked(state->stutterHold);
    mStutterSliceKnob->setValue(state->stutterSliceMs, false);
    mStutterRateKnob->setValue(state->stutterRate, false);
    mStutterJitterKnob->setValue(state->stutterJitter, false);
    mStutterMixKnob->setValue(state->stutterMix, false);

    mSpectralEnableBtn->setChecked(state->spectralEnabled);
    mSpectralFreezeBtn->setChecked(state->spectralFreeze);
    mSpectralSmearKnob->setValue(state->spectralSmear, false);
    mSpectralScrambleKnob->setValue(state->spectralScramble, false);
    mSpectralToneKnob->setValue(state->spectralToneHz, false);
    mSpectralMixKnob->setValue(state->spectralMix, false);

    mPitchEnableBtn->setChecked(state->pitchEnabled);
    mPitchSemisKnob->setValue(state->pitchSemis, false);
    mPitchFreqKnob->setValue(state->pitchFreqShiftHz, false);
    mPitchDispKnob->setValue(state->pitchDisp, false);
    mPitchFbKnob->setValue(state->pitchFeedback, false);
    mPitchMixKnob->setValue(state->pitchMix, false);

    mGateEnableBtn->setChecked(state->gateEnabled);
    mGateModeCombo->setCurrentIndex(qBound(0, state->gateMode, 3));
    mGateRateKnob->setValue(state->gateRateHz, false);
    mGateDepthKnob->setValue(state->gateDepth, false);
    mGateDutyKnob->setValue(state->gateDuty, false);
    mGateChaosKnob->setValue(state->gateChaos, false);

    mResonEnableBtn->setChecked(state->resonEnabled);
    mResonModeCombo->setCurrentIndex(qBound(0, state->resonMode, 3));
    mResonPitchKnob->setValue(state->resonPitchMidi, false);
    mResonDecayKnob->setValue(state->resonDecaySec, false);
    mResonSweepKnob->setValue(state->resonSweep, false);
    mResonMixKnob->setValue(state->resonMix, false);

    mUpdatingUi = false;
}

// ============================================================================
// PerfMixerWidget
// ============================================================================

PerfMixerWidget::PerfMixerWidget(ScProcess* scLang, ScServer* scServer, QWidget* parent):
    QWidget(parent),
    mLang(scLang),
    mServer(scServer) {
    setStyleSheet("PerfMixerWidget { background-color: #0d1117; }");

    mOscOutSocket = new QUdpSocket(this);
    mMeterSocket = new QUdpSocket(this);
    if (mMeterSocket->bind(QHostAddress::LocalHost, 0)) {
        mMeterPort = mMeterSocket->localPort();
    }
    connect(mMeterSocket, &QUdpSocket::readyRead, this, &PerfMixerWidget::onMeterDatagrams);

    QVBoxLayout* root = new QVBoxLayout(this);
    root->setContentsMargins(4, 3, 4, 4);
    root->setSpacing(4);

    // Header Bar (wrapping FlowLayout so narrow docks never overflow)
    QWidget* hdrBar = new QWidget;
    FlowLayout* hdr = new FlowLayout(hdrBar, 0, 5, 3);
    hdr->setContentsMargins(2, 0, 2, 0);

    QLabel* title = new QLabel(tr("Performance Mixer"));
    title->setStyleSheet("QLabel { color: #e6edf3; font-size: 11px; font-weight: bold; }");
    hdr->addWidget(title);

    mCountLabel = new QLabel(tr("0 Active"));
    mCountLabel->setStyleSheet("QLabel { background: #1f2833; color: #7fb3d5; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    hdr->addWidget(mCountLabel);

    mEnableBtn = new QPushButton(tr("Active"));
    mEnableBtn->setCheckable(true);
    mEnableBtn->setChecked(true);
    mEnableBtn->setFixedHeight(20);
    mEnableBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 8px; }"
        "QPushButton:checked { background: #145a32; color: #2ecc71; border-color: #2ecc71; }");
    connect(mEnableBtn, &QPushButton::clicked, this, [this](bool on) {
        mMixerEnabled = on;
        mEnableBtn->setText(on ? tr("Active") : tr("Bypassed"));
        sendLangRequest(QStringLiteral("perfMixerSetEnabled"), on ? QStringLiteral("1") : QStringLiteral("0"));
    });
    hdr->addWidget(mEnableBtn);

    mRecBtn = new QPushButton(tr("Rec Multitrack"));
    mRecBtn->setCheckable(true);
    mRecBtn->setChecked(false);
    mRecBtn->setFixedHeight(20);
    mRecBtn->setToolTip(tr("Record each Performance Mixer voice (plus Master Mix) to a multitrack buffer.\nBuffer: %1").arg(multitrackBufferDir()));
    mRecBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #e6b0aa; border: 1px solid #5c2a2a; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 8px; }"
        "QPushButton:hover { background: #331c1c; border-color: #c0392b; }"
        "QPushButton:checked { background: #922b21; color: #ffffff; border-color: #e74c3c; }");
    connect(mRecBtn, &QPushButton::clicked, this, [this](bool on) {
        if (on)
            startMultitrackRecording();
        else
            stopMultitrackRecording();
    });
    hdr->addWidget(mRecBtn);

    mSaveRecBtn = new QPushButton(tr("Save Rec"));
    mSaveRecBtn->setFixedHeight(20);
    mSaveRecBtn->setVisible(false);
    mSaveRecBtn->setToolTip(tr("Export buffered multitrack recordings with leading-silence sync now"));
    mSaveRecBtn->setStyleSheet(
        "QPushButton { background: #1b4f72; color: #d6eaf8; border: 1px solid #3498db; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
        "QPushButton:hover { background: #21618c; }");
    connect(mSaveRecBtn, &QPushButton::clicked, this, [this]() {
        promptAndSaveMultitrackBuffer(this, false);
    });
    hdr->addWidget(mSaveRecBtn);

    mRecElapsedTimer = new QTimer(this);
    mRecElapsedTimer->setInterval(1000);
    connect(mRecElapsedTimer, &QTimer::timeout, this, &PerfMixerWidget::onRecElapsedTick);

    mRecAckTimer = new QTimer(this);
    mRecAckTimer->setInterval(900);
    connect(mRecAckTimer, &QTimer::timeout, this, &PerfMixerWidget::onRecAckTimeout);

    mClearSoloBtn = new QPushButton(tr("Clear Solo"));
    mClearSoloBtn->setFixedHeight(20);
    mClearSoloBtn->setStyleSheet("QPushButton { background: #21262d; color: #d0d7de; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 7px; }");
    connect(mClearSoloBtn, &QPushButton::clicked, this, [this]() {
        for (auto it = mTracks.begin(); it != mTracks.end(); ++it)
            it->soloed = false;
        applySoloDims();
        for (auto it = mStripWidgets.begin(); it != mStripWidgets.end(); ++it) {
            if (mTracks.contains(it.key()))
                it.value()->syncFromState(mTracks[it.key()], it.key() == mSelectedTrackId);
        }
    });
    hdr->addWidget(mClearSoloBtn);

    mResetAllBtn = new QPushButton(tr("Reset Strips"));
    mResetAllBtn->setFixedHeight(20);
    mResetAllBtn->setStyleSheet("QPushButton { background: #21262d; color: #d0d7de; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 7px; }");
    connect(mResetAllBtn, &QPushButton::clicked, this, [this]() {
        for (auto it = mTracks.begin(); it != mTracks.end(); ++it) {
            it->volumeDb = 0.0f;
            it->pan = 0.0f;
            it->muted = false;
            it->soloed = false;
        }
        applySoloDims();
        for (auto it = mStripWidgets.begin(); it != mStripWidgets.end(); ++it) {
            if (mTracks.contains(it.key())) {
                sendCoreOsc(mTracks[it.key()]);
                it.value()->syncFromState(mTracks[it.key()], it.key() == mSelectedTrackId);
            }
        }
    });
    hdr->addWidget(mResetAllBtn);

    mClearDesignBtn = new QPushButton(tr("Clear Design"));
    mClearDesignBtn->setFixedHeight(20);
    mClearDesignBtn->setToolTip(tr("Clear active Design synthesizer: closes GUI window, frees MIDIdefs, synths, groups, and buses to free system resources"));
    mClearDesignBtn->setStyleSheet(
        "QPushButton { background: #2b1d17; color: #e59866; border: 1px solid #6e3b23; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
        "QPushButton:hover { background: #d35400; color: #ffffff; border-color: #f39c12; }");
    connect(mClearDesignBtn, &QPushButton::clicked, this, [this]() {
        requestClearDesignSynth();
    });
    hdr->addWidget(mClearDesignBtn);

    mSyncBtn = new QPushButton(tr("Sync"));
    mSyncBtn->setFixedHeight(20);
    mSyncBtn->setStyleSheet("QPushButton { background: #21262d; color: #7fb3d5; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 7px; }");
    connect(mSyncBtn, &QPushButton::clicked, this, [this]() {
        sendLangRequest(QStringLiteral("perfMixerSyncNow"));
    });
    hdr->addWidget(mSyncBtn);

    mMidiRefreshBtn = new QPushButton(tr("MIDI \u21BB"));
    mMidiRefreshBtn->setFixedHeight(20);
    mMidiRefreshBtn->setToolTip(tr("Refresh available MIDI controller inputs for Design synth tracks"));
    mMidiRefreshBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #f8c471; border: 1px solid #6e3b23; border-radius: 3px; font-size: 9px; padding: 0 6px; }"
        "QPushButton:hover { background: #442214; color: #ffffff; border-color: #d35400; }");
    connect(mMidiRefreshBtn, &QPushButton::clicked, this, [this]() {
        emit refreshMidiControllersRequested();
    });
    hdr->addWidget(mMidiRefreshBtn);

    mMasterVolLabel = new QLabel(tr("Master: 0.0 dB"));
    mMasterVolLabel->setStyleSheet("QLabel { color: #aeb6bf; font-size: 9px; font-family: 'Consolas', monospace; }");
    hdr->addWidget(mMasterVolLabel);

    // Persistent Performer Voice Live Output Controls (synchronized with X-Append panel)
    mVoiceToggleBtn = new QPushButton(tr("Voice: OFF"));
    mVoiceToggleBtn->setCheckable(true);
    mVoiceToggleBtn->setChecked(false);
    mVoiceToggleBtn->setFixedHeight(20);
    mVoiceToggleBtn->setToolTip(tr("Route live performer microphone (SoundIn) through a persistent Performance Mixer track (with FX, metering & Master output). Survives 'Obrigado.' clears and CmdPeriod."));
    mVoiceToggleBtn->setStyleSheet(
        "QPushButton { background: #162426; color: #7fb3b3; border: 1px solid #2c4a4e; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
        "QPushButton:hover { border-color: #1abc9c; }"
        "QPushButton:checked { background: #117864; color: #ffffff; border-color: #48c9b0; }");
    connect(mVoiceToggleBtn, &QPushButton::clicked, this, [this](bool on) {
        setPerformerVoiceEnabled(on);
    });
    hdr->addWidget(mVoiceToggleBtn);

    mVoiceInCombo = new QComboBox;
    mVoiceInCombo->setFixedHeight(20);
    mVoiceInCombo->setToolTip(tr("Hardware audio input channel for Performer Voice (SoundIn.ar index)"));
    mVoiceInCombo->setStyleSheet(
        "QComboBox { background: #1c2430; color: #a3e4d7; border: 1px solid #2c4a4e; border-radius: 3px; font-size: 9px; padding: 0 4px; }"
        "QComboBox QAbstractItemView { background: #161b22; color: #e6edf3; selection-background-color: #117864; font-size: 9px; }");
    for (int ch = 0; ch < 4; ++ch)
        mVoiceInCombo->addItem(tr("In %1").arg(ch + 1), ch);
    connect(mVoiceInCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (idx >= 0)
            setPerformerVoiceInputChannel(mVoiceInCombo->itemData(idx).toInt());
    });
    hdr->addWidget(mVoiceInCombo);

    mVoiceVolSlider = new QSlider(Qt::Horizontal);
    mVoiceVolSlider->setRange(-600, 120); // -60.0 dB to +12.0 dB
    mVoiceVolSlider->setValue(0);
    mVoiceVolSlider->setFixedWidth(74);
    mVoiceVolSlider->setFixedHeight(18);
    mVoiceVolSlider->setToolTip(tr("Performer Voice live output volume (-60.0 to +12.0 dB)"));
    mVoiceVolSlider->setStyleSheet(
        "QSlider::groove:horizontal { background: #0d1117; height: 5px; border-radius: 2px; border: 1px solid #2c4a4e; }"
        "QSlider::sub-page:horizontal { background: #16a085; border-radius: 2px; }"
        "QSlider::handle:horizontal { background: #a3e4d7; border: 1px solid #117864; width: 10px; margin: -4px 0; border-radius: 2px; }");
    connect(mVoiceVolSlider, &QSlider::valueChanged, this, [this](int val) {
        setPerformerVoiceVolumeDb(val / 10.0f);
    });
    hdr->addWidget(mVoiceVolSlider);

    mVoiceDbLabel = new QLabel(QStringLiteral("0.0 dB"));
    mVoiceDbLabel->setStyleSheet("QLabel { color: #76d7c4; font-size: 9px; font-family: 'Consolas', monospace; min-width: 38px; }");
    hdr->addWidget(mVoiceDbLabel);

    mFxToggleBtn = new QPushButton(tr("FX Rack"));
    mFxToggleBtn->setCheckable(true);
    mFxToggleBtn->setChecked(true);
    mFxToggleBtn->setFixedHeight(20);
    mFxToggleBtn->setStyleSheet(
        "QPushButton { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 0 8px; }"
        "QPushButton:checked { background: #1f618d; color: #ebf5fb; border-color: #5dade2; }");
    hdr->addWidget(mFxToggleBtn);
    root->addWidget(hdrBar);

    // Resizable Splitter: Channel Strips (left) + FX Inspector (right)
    mMainSplitter = new QSplitter(Qt::Horizontal);
    mMainSplitter->setHandleWidth(5);
    mMainSplitter->setChildrenCollapsible(false);
    mMainSplitter->setStyleSheet("QSplitter::handle { background: #21262d; }");

    mStripScroll = new QScrollArea;
    mStripScroll->setMinimumWidth(130);
    mStripScroll->setWidgetResizable(true);
    mStripScroll->setVerticalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
    mStripScroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAsNeeded);
    mStripScroll->setStyleSheet("QScrollArea { background: #0d1117; border: 1px solid #21262d; border-radius: 4px; }");

    mStripContainer = new QWidget;
    mStripContainer->setStyleSheet("QWidget { background: #0d1117; }");
    mStripLayout = new QHBoxLayout(mStripContainer);
    mStripLayout->setContentsMargins(6, 4, 6, 4);
    mStripLayout->setSpacing(6);

    mNoVoicesLabel = new QLabel(tr("No active voices yet.\nEvaluate SuperCollider code or run X-Append (Append / Generate / Compose / Design) to populate tracks automatically."));
    mNoVoicesLabel->setAlignment(Qt::AlignCenter);
    mNoVoicesLabel->setWordWrap(true);
    mNoVoicesLabel->setStyleSheet("QLabel { color: #6e7681; font-size: 10px; padding: 16px; }");
    mStripLayout->addWidget(mNoVoicesLabel, 1);

    mStripScroll->setWidget(mStripContainer);
    mMainSplitter->addWidget(mStripScroll);

    mFxInspector = new MixerFxInspector;
    connect(mFxToggleBtn, &QPushButton::toggled, mFxInspector, &QWidget::setVisible);
    mMainSplitter->addWidget(mFxInspector);

    mMainSplitter->setStretchFactor(0, 2);
    mMainSplitter->setStretchFactor(1, 3);

    // Top-level tabs: "Mixer" (channel strips + FX inspector) & "Synths" (Design synths + SC UI re-open)
    mViewTabs = new QTabWidget;
    mViewTabs->setDocumentMode(true);
    mViewTabs->setStyleSheet(
        "QTabWidget::pane { border: 0; background: #0d1117; }"
        "QTabBar::tab { background: #161b22; color: #8b949e; border: 1px solid #21262d; border-bottom: 0; "
        "border-top-left-radius: 4px; border-top-right-radius: 4px; padding: 3px 12px; font-size: 10px; font-weight: bold; margin-right: 2px; }"
        "QTabBar::tab:selected { background: #0d1117; color: #e6edf3; border-color: #30363d; }"
        "QTabBar::tab:hover:!selected { background: #21262d; color: #c9d1d9; }");

    mViewTabs->addTab(mMainSplitter, tr("Mixer"));

    mSynthsScroll = new QScrollArea;
    mSynthsScroll->setWidgetResizable(true);
    mSynthsScroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAlwaysOff);
    mSynthsScroll->setStyleSheet("QScrollArea { background: #0d1117; border: 1px solid #21262d; border-radius: 4px; }");

    mSynthsContainer = new QWidget;
    mSynthsContainer->setStyleSheet("QWidget { background: #0d1117; }");
    mSynthsLayout = new QVBoxLayout(mSynthsContainer);
    mSynthsLayout->setContentsMargins(8, 8, 8, 8);
    mSynthsLayout->setSpacing(6);

    mNoSynthsLabel = new QLabel(tr("No Design synths active yet.\nGenerate a Design synth in X-Append (or evaluate a Design script) to see it here and re-open its SuperCollider UI window anytime."));
    mNoSynthsLabel->setAlignment(Qt::AlignCenter);
    mNoSynthsLabel->setWordWrap(true);
    mNoSynthsLabel->setStyleSheet("QLabel { color: #6e7681; font-size: 10px; padding: 20px; }");
    mSynthsLayout->addWidget(mNoSynthsLabel, 1);

    mSynthsScroll->setWidget(mSynthsContainer);
    mViewTabs->addTab(mSynthsScroll, tr("Synths (0)"));

    root->addWidget(mViewTabs, 1);

    // Wire FX Inspector signals
    connect(mFxInspector, &MixerFxInspector::midiSourceChanged, this, [this](const QString& id, const QString& spec) {
        setTrackMidiSource(id, spec);
    });
    connect(mFxInspector, &MixerFxInspector::fxToggleRequested, this, [this](const QString& id, const QString& slot, bool on) {
        if (!mTracks.contains(id))
            return;
        PerfTrackState& tr = mTracks[id];
        if (slot == "filter") tr.filterEnabled = on;
        else if (slot == "dist") tr.distEnabled = on;
        else if (slot == "comp") tr.compEnabled = on;
        else if (slot == "delay") tr.delayEnabled = on;
        else if (slot == "reverb") tr.revEnabled = on;
        else if (slot == "stutter") tr.stutterEnabled = on;
        else if (slot == "spectral") tr.spectralEnabled = on;
        else if (slot == "pitch") tr.pitchEnabled = on;
        else if (slot == "gate") tr.gateEnabled = on;
        else if (slot == "reson") tr.resonEnabled = on;
        if (mStripWidgets.contains(id))
            mStripWidgets[id]->syncFromState(tr, id == mSelectedTrackId);
        sendLangRequest(QStringLiteral("perfMixerSetFxEnabled"), QString("%1|%2|%3").arg(id, slot, on ? "1" : "0"));
    });

    connect(mFxInspector, &MixerFxInspector::fxParamChanged, this, [this](const QString& id, const QString& slot, const QString& param, float val) {
        if (!mTracks.contains(id))
            return;
        PerfTrackState& tr = mTracks[id];
        if (slot == "filter") {
            if (param == "mode") tr.filterMode = static_cast<int>(val);
            else if (param == "freq") tr.filterFreq = val;
            else if (param == "res") tr.filterRes = val;
            else if (param == "drive") tr.filterDrive = val;
            else if (param == "mix") tr.filterMix = val;
            if (tr.filterNodeId > 0)
                sendNodeSetFloat(tr.filterNodeId, param.toLatin1().constData(), val);
        } else if (slot == "dist") {
            if (param == "mode") tr.distMode = static_cast<int>(val);
            else if (param == "drive") tr.distDrive = val;
            else if (param == "tone") tr.distTone = val;
            else if (param == "mix") tr.distMix = val;
            else if (param == "outGain") tr.distGainDb = val;
            if (tr.distNodeId > 0) {
                float sendVal = (param == "outGain") ? dbToAmp(val) : val;
                sendNodeSetFloat(tr.distNodeId, param.toLatin1().constData(), sendVal);
            }
        } else if (slot == "comp") {
            if (param == "thresh") tr.compThresh = val;
            else if (param == "ratio") tr.compRatio = val;
            else if (param == "attack") tr.compAttackMs = val;
            else if (param == "release") tr.compReleaseMs = val;
            else if (param == "makeup") tr.compMakeupDb = val;
            else if (param == "mix") tr.compMix = val;
            if (tr.compNodeId > 0) {
                float sendVal = val;
                if (param == "attack" || param == "release") sendVal = val / 1000.0f;
                else if (param == "makeup") sendVal = dbToAmp(val);
                sendNodeSetFloat(tr.compNodeId, param.toLatin1().constData(), sendVal);
            }
        } else if (slot == "delay") {
            if (param == "time") tr.delayTimeMs = val;
            else if (param == "feedback") tr.delayFeedback = val;
            else if (param == "damp") tr.delayDampHz = val;
            else if (param == "spread") tr.delaySpread = val;
            else if (param == "mix") tr.delayMix = val;
            if (tr.delayNodeId > 0) {
                float sendVal = (param == "time") ? (val / 1000.0f) : val;
                sendNodeSetFloat(tr.delayNodeId, param.toLatin1().constData(), sendVal);
            }
        } else if (slot == "reverb") {
            if (param == "room") tr.revRoom = val;
            else if (param == "damp") tr.revDamp = val;
            else if (param == "preDelay") tr.revPreDelayMs = val;
            else if (param == "lowCut") tr.revLowCutHz = val;
            else if (param == "mix") tr.revMix = val;
            if (tr.revNodeId > 0) {
                float sendVal = (param == "preDelay") ? (val / 1000.0f) : val;
                sendNodeSetFloat(tr.revNodeId, param.toLatin1().constData(), sendVal);
            }
        } else if (slot == "stutter") {
            if (param == "hold") tr.stutterHold = (val > 0.5f);
            else if (param == "slice") tr.stutterSliceMs = val;
            else if (param == "rate") tr.stutterRate = val;
            else if (param == "jitter") tr.stutterJitter = val;
            else if (param == "mix") tr.stutterMix = val;
            if (tr.stutterNodeId > 0) {
                float sendVal = (param == "slice") ? (val / 1000.0f) : val;
                sendNodeSetFloat(tr.stutterNodeId, param.toLatin1().constData(), sendVal);
            }
        } else if (slot == "spectral") {
            if (param == "freeze") tr.spectralFreeze = (val > 0.5f);
            else if (param == "smear") tr.spectralSmear = val;
            else if (param == "scramble") tr.spectralScramble = val;
            else if (param == "tone") tr.spectralToneHz = val;
            else if (param == "mix") tr.spectralMix = val;
            if (tr.spectralNodeId > 0)
                sendNodeSetFloat(tr.spectralNodeId, param.toLatin1().constData(), val);
        } else if (slot == "pitch") {
            if (param == "semis") tr.pitchSemis = val;
            else if (param == "freqShift") tr.pitchFreqShiftHz = val;
            else if (param == "disp") tr.pitchDisp = val;
            else if (param == "feedback") tr.pitchFeedback = val;
            else if (param == "mix") tr.pitchMix = val;
            if (tr.pitchNodeId > 0)
                sendNodeSetFloat(tr.pitchNodeId, param.toLatin1().constData(), val);
        } else if (slot == "gate") {
            if (param == "mode") tr.gateMode = static_cast<int>(val);
            else if (param == "rate") tr.gateRateHz = val;
            else if (param == "depth") tr.gateDepth = val;
            else if (param == "duty") tr.gateDuty = val;
            else if (param == "chaos") tr.gateChaos = val;
            if (tr.gateNodeId > 0)
                sendNodeSetFloat(tr.gateNodeId, param.toLatin1().constData(), val);
        } else if (slot == "reson") {
            if (param == "mode") tr.resonMode = static_cast<int>(val);
            else if (param == "pitch") tr.resonPitchMidi = val;
            else if (param == "decay") tr.resonDecaySec = val;
            else if (param == "sweep") tr.resonSweep = val;
            else if (param == "mix") tr.resonMix = val;
            if (tr.resonNodeId > 0)
                sendNodeSetFloat(tr.resonNodeId, param.toLatin1().constData(), val);
        }
    });

    connect(mFxInspector, &MixerFxInspector::fxResetRequested, this, [this](const QString& id, const QString& slot) {
        if (!mTracks.contains(id))
            return;
        PerfTrackState& tr = mTracks[id];
        if (slot == "filter") {
            tr.filterMode = 0; tr.filterFreq = 2400.0f; tr.filterRes = 0.25f; tr.filterDrive = 1.0f; tr.filterMix = 1.0f;
        } else if (slot == "dist") {
            tr.distMode = 0; tr.distDrive = 3.0f; tr.distTone = 6000.0f; tr.distMix = 0.5f; tr.distGainDb = 0.0f;
        } else if (slot == "comp") {
            tr.compThresh = -18.0f; tr.compRatio = 4.0f; tr.compAttackMs = 10.0f; tr.compReleaseMs = 150.0f; tr.compMakeupDb = 0.0f; tr.compMix = 1.0f;
        } else if (slot == "delay") {
            tr.delayTimeMs = 350.0f; tr.delayFeedback = 0.40f; tr.delayDampHz = 4500.0f; tr.delaySpread = 0.35f; tr.delayMix = 0.30f;
        } else if (slot == "reverb") {
            tr.revRoom = 0.65f; tr.revDamp = 0.40f; tr.revPreDelayMs = 15.0f; tr.revLowCutHz = 120.0f; tr.revMix = 0.30f;
        } else if (slot == "stutter") {
            tr.stutterHold = false; tr.stutterSliceMs = 125.0f; tr.stutterRate = 1.0f; tr.stutterJitter = 0.0f; tr.stutterMix = 1.0f;
        } else if (slot == "spectral") {
            tr.spectralFreeze = false; tr.spectralSmear = 0.25f; tr.spectralScramble = 0.0f; tr.spectralToneHz = 8000.0f; tr.spectralMix = 0.60f;
        } else if (slot == "pitch") {
            tr.pitchSemis = 12.0f; tr.pitchFreqShiftHz = 0.0f; tr.pitchDisp = 0.10f; tr.pitchFeedback = 0.25f; tr.pitchMix = 0.40f;
        } else if (slot == "gate") {
            tr.gateMode = 0; tr.gateRateHz = 4.0f; tr.gateDepth = 0.80f; tr.gateDuty = 0.50f; tr.gateChaos = 0.0f;
        } else if (slot == "reson") {
            tr.resonMode = 0; tr.resonPitchMidi = 57.0f; tr.resonDecaySec = 0.60f; tr.resonSweep = 0.15f; tr.resonMix = 0.45f;
        }
        sendAllFxOsc(tr, slot);
        if (id == mSelectedTrackId)
            mFxInspector->setTrack(&tr);
    });

    // Wire ScProcess & ScServer
    connect(mLang, &ScProcess::response, this, &PerfMixerWidget::onScLangResponse);
    connect(mServer, &ScServer::runningStateChanged, this, &PerfMixerWidget::onServerRunningChanged);
    connect(mServer, &ScServer::volumeChanged, this, [this](float db) {
        mMasterVolLabel->setText(QString("Master: %1 dB").arg(db, 0, 'f', 1));
    });
    connect(mServer, &ScServer::mutedChanged, this, [this](bool muted) {
        mMasterVolLabel->setText(muted ? tr("Master: MUTED") : QString("Master: %1 dB").arg(mServer->volume(), 0, 'f', 1));
    });

    mMeterDecayTimer = new QTimer(this);
    connect(mMeterDecayTimer, &QTimer::timeout, this, &PerfMixerWidget::onMeterDecayTick);
    mMeterDecayTimer->start(33);
}

void PerfMixerWidget::onXAppendEvaluated(const QString& mode, int promptIndex, const QString& code) {
    QString badge = QStringLiteral("APP");
    if (mode == QStringLiteral("generate")) badge = QStringLiteral("GEN");
    else if (mode == QStringLiteral("compose")) badge = QStringLiteral("CMP");
    else if (mode == QStringLiteral("design")) badge = QStringLiteral("DSN");

    const QString prefix = (promptIndex > 0)
        ? (modeInitial(mode) + QString::number(promptIndex))
        : QString();

    // Only tag newly defined instruments/patterns/synthdefs so later tweak prompts or manual evaluations don't overwrite original creation origin/index
    auto recordDefs = [&](const QString& rxStr, bool overwriteExisting) {
        QRegularExpression rx(rxStr);
        auto it = rx.globalMatch(code);
        while (it.hasNext()) {
            auto m = it.next();
            const QString sym = m.captured(1);
            if ((overwriteExisting && promptIndex > 0) || !mSymbolOriginHints.contains(sym))
                mSymbolOriginHints[sym] = badge;
            if (!prefix.isEmpty() && (overwriteExisting || !mSymbolPromptPrefix.contains(sym)))
                mSymbolPromptPrefix[sym] = prefix;
        }
    };
    recordDefs(QStringLiteral("Ndef\\(\\s*\\\\(\\w+)\\s*,\\s*\\{"), true);
    recordDefs(QStringLiteral("SynthDef\\(\\s*\\\\(\\w+)\\s*,"), true);
    recordDefs(QStringLiteral("Pbindef\\(\\s*\\\\(\\w+)\\s*,"), false);

    QTimer::singleShot(120, this, [this]() {
        sendLangRequest(QStringLiteral("perfMixerSyncNow"));
    });
}

QString PerfMixerWidget::inferOriginBadge(const QString& label, const QString& kind) const {
    if (kind == QStringLiteral("voice"))
        return QStringLiteral("VOX");
    if (kind == QStringLiteral("submix"))
        return QStringLiteral("BUS");
    if (kind == QStringLiteral("design"))
        return QStringLiteral("DSN");
    if (mSymbolOriginHints.contains(label))
        return mSymbolOriginHints.value(label);
    if (kind == QStringLiteral("pbindef"))
        return QStringLiteral("CMP");
    return QStringLiteral("APP");
}

void PerfMixerWidget::onScLangResponse(const QString& selector, const QString& data) {
    if (selector == QStringLiteral("perfMixerSync")) {
        handleSyncPayload(data);
    } else if (selector == QStringLiteral("perfMixerRecState")) {
        handleRecStatePayload(data, false);
    } else if (selector == QStringLiteral("perfMixerRecStopped")) {
        handleRecStatePayload(data, true);
    } else if (selector == QStringLiteral("perfMixerDesignCleared")) {
        mTrackMidiSpecs.clear();
        emit designSynthCleared();
    } else if (selector == QStringLiteral("perfMixerTrackMidiRoute")) {
        handleTrackMidiRoutePayload(data);
    } else if (selector == QStringLiteral("perfMixerVoiceState")) {
        handleVoiceStatePayload(data);
    } else if (selector == QStringLiteral("classLibraryRecompiled")) {
        QTimer::singleShot(300, this, [this]() {
            sendLangRequest(QStringLiteral("perfMixerInit"), QString::number(mMeterPort));
            if (mVoiceEnabled) {
                sendLangRequest(QStringLiteral("perfMixerSetVoiceInBus"), QString::number(mVoiceInputChannel));
                sendLangRequest(QStringLiteral("perfMixerSetVoiceGain"), QString::number(dbToAmp(mVoiceVolumeDb), 'f', 6));
                sendLangRequest(QStringLiteral("perfMixerSetVoiceEnabled"), QStringLiteral("1"));
            }
        });
    }
}

void PerfMixerWidget::requestClearDesignSynth() {
    sendLangRequest(QStringLiteral("perfMixerClearDesign"));
    emit designSynthCleared();
}

void PerfMixerWidget::setMidiSourcesList(const QList<QPair<QString, QString>>& items, const QString&) {
    mMidiSources = items;
    for (auto it = mStripWidgets.begin(); it != mStripWidgets.end(); ++it) {
        const QString spec = mTracks.contains(it.key())
            ? mTracks[it.key()].midiSpec
            : mTrackMidiSpecs.value(it.key(), QStringLiteral("auto"));
        it.value()->setMidiSources(mMidiSources, spec);
    }
    if (mFxInspector) {
        const QString selSpec = (!mSelectedTrackId.isEmpty() && mTracks.contains(mSelectedTrackId))
            ? mTracks[mSelectedTrackId].midiSpec
            : QStringLiteral("auto");
        mFxInspector->setMidiSources(mMidiSources, selSpec);
    }
    rebuildSynthsTab();
}

void PerfMixerWidget::setTrackMidiSource(const QString& trackId, const QString& spec) {
    if (trackId.isEmpty())
        return;
    const QString cleaned = spec.trimmed().isEmpty() ? QStringLiteral("auto") : spec.trimmed();
    mTrackMidiSpecs[trackId] = cleaned;
    if (mTracks.contains(trackId)) {
        mTracks[trackId].midiSpec = cleaned;
        if (MixerChannelStrip* strip = mStripWidgets.value(trackId, nullptr)) {
            strip->syncFromState(mTracks[trackId], trackId == mSelectedTrackId);
        }
        if (trackId == mSelectedTrackId && mFxInspector) {
            mFxInspector->setTrack(&mTracks[trackId]);
        }
    }
    sendLangRequest(QStringLiteral("perfMixerSetTrackMidi"), trackId + QStringLiteral("|") + cleaned);
}

void PerfMixerWidget::handleTrackMidiRoutePayload(const QString& yamlData) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence() || root.size() < 2)
            return;
        const QString trackId = QString::fromStdString(root[0].as<std::string>());
        const QString spec = QString::fromStdString(root[1].as<std::string>());
        if (trackId.isEmpty())
            return;
        mTrackMidiSpecs[trackId] = spec;
        if (mTracks.contains(trackId)) {
            mTracks[trackId].midiSpec = spec;
            if (MixerChannelStrip* strip = mStripWidgets.value(trackId, nullptr)) {
                strip->syncFromState(mTracks[trackId], trackId == mSelectedTrackId);
            }
            if (trackId == mSelectedTrackId && mFxInspector) {
                mFxInspector->setTrack(&mTracks[trackId]);
            }
            rebuildSynthsTab();
        }
    } catch (...) {
    }
}

void PerfMixerWidget::onServerRunningChanged(bool running, const QString&, int, bool) {
    if (running) {
        sendLangRequest(QStringLiteral("perfMixerSetMeterPort"), QString::number(mMeterPort));
        QTimer::singleShot(150, this, [this]() {
            if (mVoiceEnabled) {
                sendLangRequest(QStringLiteral("perfMixerSetVoiceInBus"), QString::number(mVoiceInputChannel));
                sendLangRequest(QStringLiteral("perfMixerSetVoiceGain"), QString::number(dbToAmp(mVoiceVolumeDb), 'f', 6));
                sendLangRequest(QStringLiteral("perfMixerSetVoiceEnabled"), QStringLiteral("1"));
            }
            sendLangRequest(QStringLiteral("perfMixerSyncNow"));
            if (mPendingXAppendRec) {
                mPendingXAppendRec = false;
                ensureMultitrackRecordingForXAppend();
            }
        });
    } else {
        mTrackOrder.clear();
        mMeterIdToTrackId.clear();
        rebuildStripsLayout();
    }
}

void PerfMixerWidget::handleSyncPayload(const QString& yamlData) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence())
            return;

        QStringList newOrder;
        mMeterIdToTrackId.clear();

        for (std::size_t i = 0; i < root.size(); ++i) {
            const YAML::Node& row = root[i];
            if (!row.IsSequence() || row.size() < 11)
                continue;

            QString id = QString::fromStdString(row[0].as<std::string>());
            QString label = QString::fromStdString(row[1].as<std::string>());
            QString kind = QString::fromStdString(row[2].as<std::string>());
            int meterId = row[3].as<int>();
            int numCh = row[4].as<int>();
            int busIdx = row[5].as<int>();
            int coreId = row[6].as<int>();
            int distId = row[7].as<int>();
            int compId = row[8].as<int>();
            int delayId = row[9].as<int>();
            int revId = row[10].as<int>();
            int filterId = (row.size() >= 12) ? row[11].as<int>() : -1;
            int stutterId = (row.size() >= 13) ? row[12].as<int>() : -1;
            int spectralId = (row.size() >= 14) ? row[13].as<int>() : -1;
            int pitchId = (row.size() >= 15) ? row[14].as<int>() : -1;
            int gateId = (row.size() >= 16) ? row[15].as<int>() : -1;
            int resonId = (row.size() >= 17) ? row[16].as<int>() : -1;
            bool winOpen = (row.size() >= 18) ? (row[17].as<int>() != 0) : false;
            bool canReopen = (row.size() >= 19) ? (row[18].as<int>() != 0) : false;
            QString winTitle = (row.size() >= 20) ? QString::fromStdString(row[19].as<std::string>()) : label;

            const bool isNewTrack = !mTracks.contains(id);
            PerfTrackState& tr = mTracks[id];
            if (isNewTrack && id == QStringLiteral("voice:performer")) {
                tr.volumeDb = mVoiceVolumeDb;
            }
            bool coreChanged = (tr.coreNodeId != coreId && coreId > 0);
            bool distSpawned = (tr.distNodeId != distId && distId > 0);
            bool filterSpawned = (tr.filterNodeId != filterId && filterId > 0);
            bool compSpawned = (tr.compNodeId != compId && compId > 0);
            bool delaySpawned = (tr.delayNodeId != delayId && delayId > 0);
            bool revSpawned = (tr.revNodeId != revId && revId > 0);
            bool stutterSpawned = (tr.stutterNodeId != stutterId && stutterId > 0);
            bool spectralSpawned = (tr.spectralNodeId != spectralId && spectralId > 0);
            bool pitchSpawned = (tr.pitchNodeId != pitchId && pitchId > 0);
            bool gateSpawned = (tr.gateNodeId != gateId && gateId > 0);
            bool resonSpawned = (tr.resonNodeId != resonId && resonId > 0);

            tr.id = id;
            tr.label = label;
            if (mSymbolPromptPrefix.contains(label))
                tr.promptPrefix = mSymbolPromptPrefix.value(label);
            tr.kind = kind;
            tr.originBadge = inferOriginBadge(label, kind);
            tr.designWindowOpen = winOpen;
            tr.designCanReopenUi = canReopen;
            tr.designWindowTitle = winTitle.isEmpty() ? label : winTitle;
            if (mTrackMidiSpecs.contains(id))
                tr.midiSpec = mTrackMidiSpecs.value(id);
            tr.meterId = meterId;
            tr.numChannels = numCh;
            tr.busIndex = busIdx;
            tr.coreNodeId = coreId;
            tr.distNodeId = distId;
            tr.filterNodeId = filterId;
            tr.compNodeId = compId;
            tr.delayNodeId = delayId;
            tr.revNodeId = revId;
            tr.stutterNodeId = stutterId;
            tr.spectralNodeId = spectralId;
            tr.pitchNodeId = pitchId;
            tr.gateNodeId = gateId;
            tr.resonNodeId = resonId;
            tr.distEnabled = (distId > 0);
            tr.filterEnabled = (filterId > 0);
            tr.compEnabled = (compId > 0);
            tr.delayEnabled = (delayId > 0);
            tr.revEnabled = (revId > 0);
            tr.stutterEnabled = (stutterId > 0);
            tr.spectralEnabled = (spectralId > 0);
            tr.pitchEnabled = (pitchId > 0);
            tr.gateEnabled = (gateId > 0);
            tr.resonEnabled = (resonId > 0);

            newOrder.append(id);
            mMeterIdToTrackId[meterId] = id;

            if (coreChanged)
                sendCoreOsc(tr);
            if (filterSpawned)
                sendAllFxOsc(tr, QStringLiteral("filter"));
            if (distSpawned)
                sendAllFxOsc(tr, QStringLiteral("dist"));
            if (compSpawned)
                sendAllFxOsc(tr, QStringLiteral("comp"));
            if (delaySpawned)
                sendAllFxOsc(tr, QStringLiteral("delay"));
            if (revSpawned)
                sendAllFxOsc(tr, QStringLiteral("reverb"));
            if (stutterSpawned)
                sendAllFxOsc(tr, QStringLiteral("stutter"));
            if (spectralSpawned)
                sendAllFxOsc(tr, QStringLiteral("spectral"));
            if (pitchSpawned)
                sendAllFxOsc(tr, QStringLiteral("pitch"));
            if (gateSpawned)
                sendAllFxOsc(tr, QStringLiteral("gate"));
            if (resonSpawned)
                sendAllFxOsc(tr, QStringLiteral("reson"));
        }

        mTrackOrder = newOrder;
        if (!mTrackOrder.contains(mSelectedTrackId)) {
            mSelectedTrackId = mTrackOrder.isEmpty() ? QString() : mTrackOrder.first();
        }
        applySoloDims();
        rebuildStripsLayout();
    } catch (...) {
    }
}

void PerfMixerWidget::rebuildStripsLayout() {
    while (QLayoutItem* item = mStripLayout->takeAt(0)) {
        if (item->widget() && item->widget() != mNoVoicesLabel && !mTrackOrder.contains(item->widget()->objectName())) {
            item->widget()->deleteLater();
        }
        delete item;
    }

    for (auto it = mStripWidgets.begin(); it != mStripWidgets.end();) {
        if (!mTrackOrder.contains(it.key())) {
            it.value()->deleteLater();
            it = mStripWidgets.erase(it);
        } else {
            ++it;
        }
    }

    if (mTrackOrder.isEmpty()) {
        mNoVoicesLabel->setVisible(true);
        mStripLayout->addWidget(mNoVoicesLabel, 1);
        mCountLabel->setText(tr("0 Active"));
        mFxInspector->setTrack(nullptr);
        if (mClearDesignBtn) {
            mClearDesignBtn->setStyleSheet(
                "QPushButton { background: #2b1d17; color: #e59866; border: 1px solid #6e3b23; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
                "QPushButton:hover { background: #d35400; color: #ffffff; border-color: #f39c12; }");
        }
        rebuildSynthsTab();
        return;
    }

    bool hasActiveDesignTrack = false;
    mNoVoicesLabel->setVisible(false);
    for (const QString& id : mTrackOrder) {
        if (mTracks.contains(id)) {
            const PerfTrackState& ts = mTracks[id];
            if (ts.kind == QStringLiteral("design")
                || ts.originBadge == QStringLiteral("DSN")
                || id == QStringLiteral("ndef:subtractiveDesign")) {
                hasActiveDesignTrack = true;
            }
        }
        MixerChannelStrip* strip = mStripWidgets.value(id, nullptr);
        if (!strip) {
            strip = new MixerChannelStrip(id, mStripContainer);
            strip->setObjectName(id);
            connect(strip, &MixerChannelStrip::selectedRequested, this, &PerfMixerWidget::selectTrack);
            connect(strip, &MixerChannelStrip::volumeChanged, this, [this](const QString& tid, float db) {
                if (!mTracks.contains(tid)) return;
                mTracks[tid].volumeDb = db;
                sendCoreOsc(mTracks[tid]);
                if (tid == QStringLiteral("voice:performer")) {
                    mVoiceVolumeDb = qBound(-60.0f, db, 12.0f);
                    syncVoiceUi();
                    sendLangRequest(QStringLiteral("perfMixerSetVoiceGain"), QString::number(dbToAmp(mVoiceVolumeDb), 'f', 6));
                    emit performerVoiceStateChanged(mVoiceEnabled, mVoiceVolumeDb, mVoiceInputChannel);
                }
            });
            connect(strip, &MixerChannelStrip::panChanged, this, [this](const QString& tid, float pan) {
                if (!mTracks.contains(tid)) return;
                mTracks[tid].pan = pan;
                sendCoreOsc(mTracks[tid]);
            });
            connect(strip, &MixerChannelStrip::muteToggled, this, [this](const QString& tid, bool muted) {
                if (!mTracks.contains(tid)) return;
                mTracks[tid].muted = muted;
                sendCoreOsc(mTracks[tid]);
            });
            connect(strip, &MixerChannelStrip::soloToggled, this, [this](const QString& tid, bool soloed) {
                if (!mTracks.contains(tid)) return;
                mTracks[tid].soloed = soloed;
                applySoloDims();
            });
            connect(strip, &MixerChannelStrip::fxToggleRequested, this, [this](const QString& tid, const QString& slot, bool on) {
                if (!mTracks.contains(tid)) return;
                PerfTrackState& tr = mTracks[tid];
                bool isCreative = false;
                if (slot == "filter") tr.filterEnabled = on;
                else if (slot == "dist") tr.distEnabled = on;
                else if (slot == "comp") tr.compEnabled = on;
                else if (slot == "delay") tr.delayEnabled = on;
                else if (slot == "reverb") tr.revEnabled = on;
                else if (slot == "stutter") { tr.stutterEnabled = on; isCreative = true; }
                else if (slot == "spectral") { tr.spectralEnabled = on; isCreative = true; }
                else if (slot == "pitch") { tr.pitchEnabled = on; isCreative = true; }
                else if (slot == "gate") { tr.gateEnabled = on; isCreative = true; }
                else if (slot == "reson") { tr.resonEnabled = on; isCreative = true; }
                mFxInspector->showCreativeTab(isCreative);
                sendLangRequest(QStringLiteral("perfMixerSetFxEnabled"), QString("%1|%2|%3").arg(tid, slot, on ? "1" : "0"));
                if (tid == mSelectedTrackId)
                    mFxInspector->setTrack(&tr);
            });
            connect(strip, &MixerChannelStrip::stopTrackRequested, this, [this](const QString& tid) {
                int designCount = 0;
                for (const QString& k : mTrackOrder) {
                    if (mTracks.contains(k) && mTracks[k].kind == QStringLiteral("design"))
                        ++designCount;
                }
                const bool isDesign = (mTracks.contains(tid)
                                       && (mTracks[tid].kind == QStringLiteral("design")
                                           || mTracks[tid].originBadge == QStringLiteral("DSN")
                                           || tid == QStringLiteral("ndef:subtractiveDesign")));
                sendLangRequest(QStringLiteral("perfMixerStopTrack"), tid);
                if (isDesign && designCount <= 1)
                    emit designSynthCleared();
            });
            connect(strip, &MixerChannelStrip::midiSourceChanged, this, [this](const QString& tid, const QString& spec) {
                setTrackMidiSource(tid, spec);
            });
            strip->setMidiSources(mMidiSources, mTracks[id].midiSpec);
            mStripWidgets[id] = strip;
        }
        strip->syncFromState(mTracks[id], id == mSelectedTrackId);
        mStripLayout->addWidget(strip);
    }
    mStripLayout->addStretch(1);

    mCountLabel->setText(tr("%1 Active").arg(mTrackOrder.size()));
    mFxInspector->setTrack(mSelectedTrackId.isEmpty() ? nullptr : &mTracks[mSelectedTrackId]);
    if (mClearDesignBtn) {
        mClearDesignBtn->setStyleSheet(hasActiveDesignTrack
            ? "QPushButton { background: #5c2612; color: #ffd0a6; border: 1px solid #e67e22; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
              "QPushButton:hover { background: #d35400; color: #ffffff; border-color: #f39c12; }"
            : "QPushButton { background: #2b1d17; color: #e59866; border: 1px solid #6e3b23; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 0 7px; }"
              "QPushButton:hover { background: #d35400; color: #ffffff; border-color: #f39c12; }");
    }
    rebuildSynthsTab();
}

void PerfMixerWidget::rebuildSynthsTab() {
    if (!mSynthsLayout || !mViewTabs)
        return;

    while (QLayoutItem* item = mSynthsLayout->takeAt(0)) {
        if (item->widget() && item->widget() != mNoSynthsLabel) {
            item->widget()->deleteLater();
        }
        delete item;
    }

    QStringList designIds;
    for (const QString& id : mTrackOrder) {
        if (!mTracks.contains(id))
            continue;
        const PerfTrackState& tr = mTracks[id];
        if (tr.kind == QStringLiteral("design")
            || tr.originBadge == QStringLiteral("DSN")
            || id == QStringLiteral("ndef:subtractiveDesign")) {
            designIds.append(id);
        }
    }

    mViewTabs->setTabText(1, tr("Synths (%1)").arg(designIds.size()));

    if (designIds.isEmpty()) {
        if (mNoSynthsLabel) {
            mNoSynthsLabel->setVisible(true);
            mSynthsLayout->addWidget(mNoSynthsLabel, 1);
        }
        return;
    }

    if (mNoSynthsLabel)
        mNoSynthsLabel->setVisible(false);

    for (const QString& id : designIds) {
        const PerfTrackState& track = mTracks[id];
        QFrame* card = new QFrame(mSynthsContainer);
        card->setStyleSheet(
            "QFrame { background: #161b22; border: 1px solid #30363d; border-radius: 6px; }");
        QHBoxLayout* row = new QHBoxLayout(card);
        row->setContentsMargins(10, 8, 10, 8);
        row->setSpacing(8);

        QLabel* badge = new QLabel(track.promptPrefix.isEmpty() ? QStringLiteral("DSN") : track.promptPrefix);
        badge->setAlignment(Qt::AlignCenter);
        badge->setFixedWidth(36);
        badge->setStyleSheet(
            "QLabel { background: #5c2612; color: #ffd0a6; border: 1px solid #e67e22; "
            "border-radius: 3px; font-size: 9px; font-weight: bold; padding: 2px 4px; }");
        row->addWidget(badge);

        QVBoxLayout* infoCol = new QVBoxLayout;
        infoCol->setContentsMargins(0, 0, 0, 0);
        infoCol->setSpacing(2);
        QString titleText = track.designWindowTitle.isEmpty() ? track.label : track.designWindowTitle;
        QLabel* titleLbl = new QLabel(titleText);
        titleLbl->setStyleSheet("QLabel { color: #e6edf3; font-size: 11px; font-weight: bold; border: 0; }");
        infoCol->addWidget(titleLbl);

        int activeFx = (track.filterEnabled ? 1 : 0) + (track.distEnabled ? 1 : 0) + (track.compEnabled ? 1 : 0)
            + (track.delayEnabled ? 1 : 0) + (track.revEnabled ? 1 : 0) + (track.stutterEnabled ? 1 : 0)
            + (track.spectralEnabled ? 1 : 0) + (track.pitchEnabled ? 1 : 0) + (track.gateEnabled ? 1 : 0)
            + (track.resonEnabled ? 1 : 0);
        QLabel* metaLbl = new QLabel(
            QStringLiteral("%1  |  Bus %2  |  %3 FX active").arg(track.label).arg(track.busIndex).arg(activeFx));
        metaLbl->setStyleSheet("QLabel { color: #8b949e; font-size: 9px; border: 0; }");
        infoCol->addWidget(metaLbl);
        row->addLayout(infoCol, 1);

        QLabel* uiStateLbl = new QLabel(
            track.designWindowOpen ? tr("UI Open")
                                   : (track.designCanReopenUi ? tr("UI Closed") : tr("No UI")));
        uiStateLbl->setStyleSheet(
            track.designWindowOpen
                ? "QLabel { background: #145a32; color: #2ecc71; border: 1px solid #27ae60; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 2px 6px; }"
                : (track.designCanReopenUi
                    ? "QLabel { background: #4a3210; color: #f5b041; border: 1px solid #d68910; border-radius: 3px; font-size: 9px; font-weight: bold; padding: 2px 6px; }"
                    : "QLabel { background: #21262d; color: #8b949e; border: 1px solid #30363d; border-radius: 3px; font-size: 9px; padding: 2px 6px; }"));
        row->addWidget(uiStateLbl);

        QPushButton* openUiBtn = new QPushButton(track.designWindowOpen ? tr("Show UI") : tr("Reopen UI"));
        openUiBtn->setEnabled(track.designWindowOpen || track.designCanReopenUi);
        openUiBtn->setFixedHeight(24);
        openUiBtn->setStyleSheet(
            "QPushButton { background: #1f618d; color: #ebf5fb; border: 1px solid #5dade2; border-radius: 3px; font-size: 10px; font-weight: bold; padding: 0 10px; }"
            "QPushButton:hover { background: #2980b9; }"
            "QPushButton:disabled { background: #21262d; color: #6e7681; border-color: #30363d; }");
        connect(openUiBtn, &QPushButton::clicked, this, [this, id]() {
            sendLangRequest(QStringLiteral("perfMixerOpenDesignUi"), id);
        });
        row->addWidget(openUiBtn);

        // Per-Synth MIDI Controller selector (independent routing for concurrent Design synths)
        QComboBox* midiCombo = new QComboBox;
        midiCombo->setFixedHeight(24);
        midiCombo->setMinimumWidth(145);
        midiCombo->setMaximumWidth(200);
        midiCombo->setToolTip(tr("Assign which MIDI controller drives this specific Design synthesizer"));
        midiCombo->setStyleSheet(
            "QComboBox { background: #161b22; color: #f5b041; border: 1px solid #5a4320; border-radius: 3px; font-size: 9px; padding: 0 6px; }"
            "QComboBox:hover { border-color: #d68910; }"
            "QComboBox QAbstractItemView { background: #161b22; color: #e6edf3; selection-background-color: #2874a6; }");
        midiCombo->addItem(tr("MIDI: Auto"), QStringLiteral("auto"));
        midiCombo->addItem(tr("MIDI: All (Omni)"), QStringLiteral("omni"));
        midiCombo->addItem(tr("MIDI: Off"), QStringLiteral("none"));
        for (const auto& src : mMidiSources) {
            if (src.second == QLatin1String("auto") || src.second == QLatin1String("omni") || src.second == QLatin1String("none"))
                continue;
            midiCombo->addItem(QStringLiteral("MIDI: ") + src.first, src.second);
        }
        const QString curSpec = track.midiSpec.isEmpty() ? mTrackMidiSpecs.value(id, QStringLiteral("auto")) : track.midiSpec;
        int midiIdx = midiCombo->findData(curSpec);
        if (midiIdx < 0) midiIdx = 0;
        midiCombo->setCurrentIndex(midiIdx);
        connect(midiCombo, QOverload<int>::of(&QComboBox::activated), this, [this, id, midiCombo](int idx) {
            if (idx < 0) return;
            setTrackMidiSource(id, midiCombo->itemData(idx).toString());
        });
        row->addWidget(midiCombo);

        QPushButton* midiRefreshBtn = new QPushButton(QString::fromUtf8("\xE2\x86\xBB"));
        midiRefreshBtn->setFixedSize(22, 24);
        midiRefreshBtn->setToolTip(tr("Refresh connected MIDI controllers"));
        midiRefreshBtn->setStyleSheet(
            "QPushButton { background: #21262d; color: #f5b041; border: 1px solid #30363d; border-radius: 3px; font-size: 11px; padding: 0; }"
            "QPushButton:hover { background: #30363d; color: #ffffff; }");
        connect(midiRefreshBtn, &QPushButton::clicked, this, [this]() {
            emit refreshMidiControllersRequested();
        });
        row->addWidget(midiRefreshBtn);

        QPushButton* seqBtn = new QPushButton(tr("Sequencer"));
        seqBtn->setFixedHeight(24);
        seqBtn->setToolTip(tr("Open Step Sequencer targeted at %1").arg(track.label));
        seqBtn->setStyleSheet(
            "QPushButton { background: #1e4620; color: #a9dfbf; border: 1px solid #27ae60; border-radius: 3px; font-size: 10px; font-weight: bold; padding: 0 8px; }"
            "QPushButton:hover { background: #27ae60; color: #ffffff; }");
        const QString synthLabel = track.label;
        connect(seqBtn, &QPushButton::clicked, this, [this, id, synthLabel]() {
            emit openSequencerForSynth(id, synthLabel);
        });
        row->addWidget(seqBtn);

        QPushButton* mixerBtn = new QPushButton(tr("Mixer / FX"));
        mixerBtn->setFixedHeight(24);
        mixerBtn->setStyleSheet(
            "QPushButton { background: #21262d; color: #c9d1d9; border: 1px solid #30363d; border-radius: 3px; font-size: 10px; padding: 0 8px; }"
            "QPushButton:hover { background: #30363d; color: #ffffff; }");
        connect(mixerBtn, &QPushButton::clicked, this, [this, id]() {
            selectTrack(id);
            if (mViewTabs)
                mViewTabs->setCurrentIndex(0);
        });
        row->addWidget(mixerBtn);

        QPushButton* stopBtn = new QPushButton(tr("Stop"));
        stopBtn->setFixedHeight(24);
        stopBtn->setStyleSheet(
            "QPushButton { background: #4a1c1c; color: #f1948a; border: 1px solid #922b21; border-radius: 3px; font-size: 10px; font-weight: bold; padding: 0 8px; }"
            "QPushButton:hover { background: #c0392b; color: #ffffff; }");
        connect(stopBtn, &QPushButton::clicked, this, [this, id, designCount = designIds.size()]() {
            sendLangRequest(QStringLiteral("perfMixerStopTrack"), id);
            if (designCount <= 1)
                emit designSynthCleared();
        });
        row->addWidget(stopBtn);

        mSynthsLayout->addWidget(card);
    }
    mSynthsLayout->addStretch(1);
}

void PerfMixerWidget::selectTrack(const QString& trackId) {
    if (mSelectedTrackId == trackId)
        return;
    mSelectedTrackId = trackId;
    for (auto it = mStripWidgets.begin(); it != mStripWidgets.end(); ++it) {
        if (mTracks.contains(it.key()))
            it.value()->syncFromState(mTracks[it.key()], it.key() == mSelectedTrackId);
    }
    mFxInspector->setTrack(mTracks.contains(mSelectedTrackId) ? &mTracks[mSelectedTrackId] : nullptr);
}

void PerfMixerWidget::applySoloDims() {
    bool anySolo = false;
    for (const QString& id : mTrackOrder) {
        if (mTracks.contains(id) && mTracks[id].soloed) {
            anySolo = true;
            break;
        }
    }
    for (const QString& id : mTrackOrder) {
        if (!mTracks.contains(id))
            continue;
        const PerfTrackState& tr = mTracks[id];
        float soloDim = (!anySolo || tr.soloed) ? 1.0f : 0.0f;
        if (tr.coreNodeId > 0)
            sendNodeSetFloat(tr.coreNodeId, "soloDim", soloDim);
    }
}

void PerfMixerWidget::sendCoreOsc(const PerfTrackState& tr) {
    if (tr.coreNodeId <= 0)
        return;
    bool anySolo = false;
    for (const QString& id : mTrackOrder) {
        if (mTracks.contains(id) && mTracks[id].soloed) {
            anySolo = true;
            break;
        }
    }
    float soloDim = (!anySolo || tr.soloed) ? 1.0f : 0.0f;
    sendNodeSetMulti(tr.coreNodeId, {
        { "amp", dbToAmp(tr.volumeDb) },
        { "pan", tr.pan },
        { "mute", tr.muted ? 1.0f : 0.0f },
        { "soloDim", soloDim }
    });
}

void PerfMixerWidget::sendAllFxOsc(const PerfTrackState& tr, const QString& fxSlot) {
    if (fxSlot == QStringLiteral("filter") && tr.filterNodeId > 0) {
        sendNodeSetMulti(tr.filterNodeId, {
            { "mode", static_cast<float>(tr.filterMode) },
            { "freq", tr.filterFreq },
            { "res", tr.filterRes },
            { "drive", tr.filterDrive },
            { "mix", tr.filterMix }
        });
    } else if (fxSlot == QStringLiteral("dist") && tr.distNodeId > 0) {
        sendNodeSetMulti(tr.distNodeId, {
            { "mode", static_cast<float>(tr.distMode) },
            { "drive", tr.distDrive },
            { "tone", tr.distTone },
            { "mix", tr.distMix },
            { "outGain", dbToAmp(tr.distGainDb) }
        });
    } else if (fxSlot == QStringLiteral("comp") && tr.compNodeId > 0) {
        sendNodeSetMulti(tr.compNodeId, {
            { "thresh", tr.compThresh },
            { "ratio", tr.compRatio },
            { "attack", tr.compAttackMs / 1000.0f },
            { "release", tr.compReleaseMs / 1000.0f },
            { "makeup", dbToAmp(tr.compMakeupDb) },
            { "mix", tr.compMix }
        });
    } else if (fxSlot == QStringLiteral("delay") && tr.delayNodeId > 0) {
        sendNodeSetMulti(tr.delayNodeId, {
            { "time", tr.delayTimeMs / 1000.0f },
            { "feedback", tr.delayFeedback },
            { "damp", tr.delayDampHz },
            { "spread", tr.delaySpread },
            { "mix", tr.delayMix }
        });
    } else if (fxSlot == QStringLiteral("reverb") && tr.revNodeId > 0) {
        sendNodeSetMulti(tr.revNodeId, {
            { "room", tr.revRoom },
            { "damp", tr.revDamp },
            { "preDelay", tr.revPreDelayMs / 1000.0f },
            { "lowCut", tr.revLowCutHz },
            { "mix", tr.revMix }
        });
    } else if (fxSlot == QStringLiteral("stutter") && tr.stutterNodeId > 0) {
        sendNodeSetMulti(tr.stutterNodeId, {
            { "hold", tr.stutterHold ? 1.0f : 0.0f },
            { "slice", tr.stutterSliceMs / 1000.0f },
            { "rate", tr.stutterRate },
            { "jitter", tr.stutterJitter },
            { "mix", tr.stutterMix }
        });
    } else if (fxSlot == QStringLiteral("spectral") && tr.spectralNodeId > 0) {
        sendNodeSetMulti(tr.spectralNodeId, {
            { "freeze", tr.spectralFreeze ? 1.0f : 0.0f },
            { "smear", tr.spectralSmear },
            { "scramble", tr.spectralScramble },
            { "tone", tr.spectralToneHz },
            { "mix", tr.spectralMix }
        });
    } else if (fxSlot == QStringLiteral("pitch") && tr.pitchNodeId > 0) {
        sendNodeSetMulti(tr.pitchNodeId, {
            { "semis", tr.pitchSemis },
            { "freqShift", tr.pitchFreqShiftHz },
            { "disp", tr.pitchDisp },
            { "feedback", tr.pitchFeedback },
            { "mix", tr.pitchMix }
        });
    } else if (fxSlot == QStringLiteral("gate") && tr.gateNodeId > 0) {
        sendNodeSetMulti(tr.gateNodeId, {
            { "mode", static_cast<float>(tr.gateMode) },
            { "rate", tr.gateRateHz },
            { "depth", tr.gateDepth },
            { "duty", tr.gateDuty },
            { "chaos", tr.gateChaos }
        });
    } else if (fxSlot == QStringLiteral("reson") && tr.resonNodeId > 0) {
        sendNodeSetMulti(tr.resonNodeId, {
            { "mode", static_cast<float>(tr.resonMode) },
            { "pitch", tr.resonPitchMidi },
            { "decay", tr.resonDecaySec },
            { "sweep", tr.resonSweep },
            { "mix", tr.resonMix }
        });
    }
}

void PerfMixerWidget::sendNodeSetFloat(int nodeId, const char* paramName, float value) {
    if (!mServer || !mServer->isRunning() || nodeId <= 0)
        return;
    char buffer[256];
    osc::OutboundPacketStream stream(buffer, sizeof(buffer));
    stream << osc::BeginMessage("/n_set") << static_cast<osc::int32>(nodeId) << paramName << value << osc::MessageTerminator();
    mOscOutSocket->writeDatagram(stream.Data(), stream.Size(), mServer->serverAddress(), static_cast<quint16>(mServer->serverPort()));
}

void PerfMixerWidget::sendNodeSetMulti(int nodeId, const QVector<QPair<const char*, float>>& pairs) {
    if (!mServer || !mServer->isRunning() || nodeId <= 0)
        return;
    char buffer[512];
    osc::OutboundPacketStream stream(buffer, sizeof(buffer));
    stream << osc::BeginMessage("/n_set") << static_cast<osc::int32>(nodeId);
    for (const auto& kv : pairs)
        stream << kv.first << kv.second;
    stream << osc::MessageTerminator();
    mOscOutSocket->writeDatagram(stream.Data(), stream.Size(), mServer->serverAddress(), static_cast<quint16>(mServer->serverPort()));
}

void PerfMixerWidget::sendLangRequest(const QString& cmd, const QString& data) {
    if (!mLang || mLang->state() != QProcess::Running)
        return;
    mLang->sendRequest(QStringLiteral("pm"), cmd, data);
}

void PerfMixerWidget::onMeterDatagrams() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    while (mMeterSocket->hasPendingDatagrams()) {
        QByteArray datagram;
        datagram.resize(static_cast<int>(mMeterSocket->pendingDatagramSize()));
        mMeterSocket->readDatagram(datagram.data(), datagram.size());
        try {
            osc::ReceivedPacket pkt(datagram.constData(), static_cast<std::size_t>(datagram.size()));
            if (!pkt.IsMessage())
                continue;
            osc::ReceivedMessage msg(pkt);
            if (std::strcmp(msg.AddressPattern(), "/pm/m") != 0)
                continue;
            osc::int32 meterId = 0;
            float peakL = 0, rmsL = 0, peakR = 0, rmsR = 0;
            msg.ArgumentStream() >> meterId >> peakL >> rmsL >> peakR >> rmsR;

            QString tid = mMeterIdToTrackId.value(meterId);
            if (tid.isEmpty() || !mTracks.contains(tid))
                continue;
            PerfTrackState& tr = mTracks[tid];
            tr.peakL = qMax(peakL, tr.peakL * 0.7f);
            tr.rmsL = rmsL;
            tr.peakR = qMax(peakR, tr.peakR * 0.7f);
            tr.rmsR = rmsR;
            if (peakL >= 0.99f || peakR >= 0.99f)
                tr.clipUntilMs = now + 1200;
            // Repaints are batched by onMeterDecayTick() at 30 Hz to avoid 600+ widget repaints/sec at 40 tracks
        } catch (...) {
        }
    }
}

void PerfMixerWidget::onMeterDecayTick() {
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    for (const QString& id : mTrackOrder) {
        if (!mTracks.contains(id))
            continue;
        PerfTrackState& tr = mTracks[id];
        if (tr.peakL > 0.001f || tr.rmsL > 0.001f || tr.peakR > 0.001f || tr.rmsR > 0.001f) {
            tr.peakL *= 0.85f;
            tr.rmsL *= 0.82f;
            tr.peakR *= 0.85f;
            tr.rmsR *= 0.82f;
            if (MixerChannelStrip* strip = mStripWidgets.value(id, nullptr))
                strip->updateMeters(tr.peakL, tr.rmsL, tr.peakR, tr.rmsR, now < tr.clipUntilMs);
        }
    }
}

// ============================================================================
// Multitrack Recording & Leading-Silence WAV Sync
// ============================================================================

QString PerfMixerWidget::defaultMultitrackBufferDir() {
    // Check drives D: and E: and prefer the one with the most free space.
    QString bestRoot;
    qint64 bestFree = -1;
    const QStringList candidates = { QStringLiteral("D:/"), QStringLiteral("E:/") };
    for (const QString& root : candidates) {
        if (!QDir(root).exists())
            continue;
        QStorageInfo si(root);
        if (si.isValid() && si.isReady() && !si.isReadOnly()) {
            const qint64 avail = si.bytesAvailable();
            if (avail > bestFree) {
                bestFree = avail;
                bestRoot = root;
            }
        }
    }
    if (!bestRoot.isEmpty())
        return QDir::cleanPath(bestRoot + QStringLiteral("sc-multitrack-buffer"));
    return QDir::cleanPath(QDir::tempPath() + QStringLiteral("/sc-multitrack-buffer"));
}

QString PerfMixerWidget::multitrackBufferDir() const {
    QSettings settings { QString::fromLatin1(kRecBufferSettingsOrg), QString::fromLatin1(kRecBufferSettingsApp) };
    QString dir = settings.value(QLatin1String(kRecBufferDirKey)).toString().trimmed();
    if (dir.isEmpty())
        return defaultMultitrackBufferDir();
    return QDir::cleanPath(dir);
}

void PerfMixerWidget::setMultitrackBufferDir(const QString& dir) {
    QString cleaned = QDir::cleanPath(dir.trimmed());
    if (cleaned.isEmpty())
        return;
    QSettings settings { QString::fromLatin1(kRecBufferSettingsOrg), QString::fromLatin1(kRecBufferSettingsApp) };
    settings.setValue(QLatin1String(kRecBufferDirKey), cleaned);
    if (mRecBtn) {
        mRecBtn->setToolTip(tr("Record each Performance Mixer voice (plus Master Mix) to a multitrack buffer.\nBuffer: %1").arg(cleaned));
    }
}

bool PerfMixerWidget::hasPendingMultitrackRecordings() const {
    if (mRecBufferSaved || mRecSessionDir.isEmpty())
        return false;
    const QVector<PerfRecTrackInfo> allTracks = collectAllSessionTracks();
    for (const PerfRecTrackInfo& info : allTracks) {
        if (QFileInfo::exists(info.rawPath) && QFileInfo(info.rawPath).size() > 44)
            return true;
    }
    return false;
}

void PerfMixerWidget::startMultitrackRecording() {
    if (mRecActive)
        return;
    if (!mServer || !mServer->isRunning()) {
        if (mRecBtn)
            mRecBtn->setChecked(false);
        QMessageBox::warning(this, tr("Multitrack Recording"),
            tr("SuperCollider audio server is not running. Boot the server before starting multitrack recording."));
        return;
    }

    // If a previous unsaved buffer exists from an earlier take in this same IDE session, ask before discarding
    if (hasPendingMultitrackRecordings()) {
        auto ans = QMessageBox::question(this, tr("Unsaved Multitrack Buffer"),
            tr("There is already an unsaved multitrack recording in the buffer.\n\n"
               "Would you like to save it before starting a new recording?\n"
               "(Clicking No will discard the previous buffer and start fresh.)"),
            QMessageBox::Yes | QMessageBox::No | QMessageBox::Cancel, QMessageBox::Yes);
        if (ans == QMessageBox::Cancel) {
            if (mRecBtn)
                mRecBtn->setChecked(false);
            return;
        }
        if (ans == QMessageBox::Yes) {
            if (!promptAndSaveMultitrackBuffer(this, false)) {
                if (mRecBtn)
                    mRecBtn->setChecked(false);
                return;
            }
        } else {
            cleanupSessionBufferDir();
        }
    }

    const QString baseDir = multitrackBufferDir();
    const QString stamp = QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd_HH-mm-ss"));
    const QString sessionDir = QDir::cleanPath(baseDir + QStringLiteral("/session_") + stamp);

    QDir d;
    if (!d.mkpath(sessionDir)) {
        if (mRecBtn)
            mRecBtn->setChecked(false);
        QMessageBox::critical(this, tr("Multitrack Buffer Error"),
            tr("Could not create multitrack buffer directory:\n%1\n\nCheck permissions or change the buffer location in Server -> Multitrack Buffer Location...").arg(sessionDir));
        return;
    }

    mRecSessionDir = sessionDir;
    mRecTracks.clear();
    mRecBufferSaved = false;
    mRecStopPending = false;
    mPendingXAppendRec = false;
    mRecScAcked = false;
    mRecAckRetries = 0;
    mRecActive = true;
    mRecStartedMs = QDateTime::currentMSecsSinceEpoch();
    if (mRecElapsedTimer)
        mRecElapsedTimer->start();
    if (mRecAckTimer)
        mRecAckTimer->start();

    sendLangRequest(QStringLiteral("perfMixerStartRec"), sessionDir);
    emit multitrackSessionStarted(sessionDir, mRecStartedMs);
    updateRecUi();
    emit multitrackRecordingChanged(true);
    emit multitrackBufferAvailabilityChanged(false);
}

void PerfMixerWidget::onRecAckTimeout() {
    if (!mRecActive || mRecScAcked || mRecSessionDir.isEmpty()) {
        if (mRecAckTimer)
            mRecAckTimer->stop();
        return;
    }
    ++mRecAckRetries;
    if (mRecAckRetries <= 3) {
        // Re-initialize ScPerfMixer (in case sclang missed initForIDE or perfMixerStartRec) and retry
        sendLangRequest(QStringLiteral("perfMixerInit"), QString::number(mMeterPort));
        sendLangRequest(QStringLiteral("perfMixerStartRec"), mRecSessionDir);
    } else {
        if (mRecAckTimer)
            mRecAckTimer->stop();
    }
    updateRecUi();
}

void PerfMixerWidget::stopMultitrackRecording() {
    mPendingXAppendRec = false;
    if (!mRecActive && !mRecStopPending)
        return;
    mRecActive = false;
    mRecStopPending = true;
    if (mRecElapsedTimer)
        mRecElapsedTimer->stop();
    if (mRecAckTimer)
        mRecAckTimer->stop();
    sendLangRequest(QStringLiteral("perfMixerStopRec"));
    emit multitrackSessionStopped(mRecSessionDir);
    updateRecUi();
    emit multitrackRecordingChanged(false);
}

void PerfMixerWidget::toggleMultitrackRecording() {
    if (mRecActive)
        stopMultitrackRecording();
    else
        startMultitrackRecording();
}

void PerfMixerWidget::ensureMultitrackRecordingForXAppend() {
    if (mRecActive || mRecStopPending)
        return;
    if (!mServer || !mServer->isRunning()) {
        // Defer auto-recording until the audio server finishes booting
        mPendingXAppendRec = true;
        return;
    }
    mPendingXAppendRec = false;
    // Automatically start recording without interrupting performance if buffer is clean
    if (hasPendingMultitrackRecordings())
        return;
    startMultitrackRecording();
}

void PerfMixerWidget::onRecElapsedTick() {
    if (!mRecActive)
        return;
    updateRecUi();
}

void PerfMixerWidget::updateRecUi() {
    if (!mRecBtn)
        return;
    mRecBtn->blockSignals(true);
    mRecBtn->setChecked(mRecActive);
    mRecBtn->blockSignals(false);

    if (mRecActive) {
        const double elapsed = qMax(0.0, (QDateTime::currentMSecsSinceEpoch() - mRecStartedMs) / 1000.0);
        const int nTracks = mRecTracks.size();
        if (!mRecScAcked && mRecAckRetries >= 3) {
            mRecBtn->setText(tr("Rec %1 (NO SC AUDIO!)").arg(formatDurationMMSS(elapsed)));
        } else {
            mRecBtn->setText(nTracks > 0
                ? tr("Rec %1 (%2)").arg(formatDurationMMSS(elapsed)).arg(nTracks)
                : tr("Rec %1").arg(formatDurationMMSS(elapsed)));
        }
    } else if (mRecStopPending) {
        mRecBtn->setText(tr("Finalizing..."));
    } else {
        mRecBtn->setText(tr("Rec Multitrack"));
    }

    const bool hasBuf = !mRecActive && !mRecStopPending && hasPendingMultitrackRecordings();
    if (mSaveRecBtn)
        mSaveRecBtn->setVisible(hasBuf);
    emit multitrackBufferAvailabilityChanged(hasBuf);
}

void PerfMixerWidget::handleRecStatePayload(const QString& yamlData, bool isStopped) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence() || root.size() < 4)
            return;

        const bool scIsRec = (root[0].as<int>() != 0);
        const QString scDir = QString::fromStdString(root[1].as<std::string>());
        if (!scDir.isEmpty())
            mRecSessionDir = scDir;

        const YAML::Node hist = root[3];
        if (hist && hist.IsSequence()) {
            QVector<PerfRecTrackInfo> parsed;
            parsed.reserve(static_cast<int>(hist.size()));
            for (std::size_t i = 0; i < hist.size(); ++i) {
                const YAML::Node& row = hist[i];
                if (!row.IsSequence() || row.size() < 9)
                    continue;
                PerfRecTrackInfo info;
                info.takeIdx = row[0].as<int>();
                info.id = QString::fromStdString(row[1].as<std::string>());
                info.label = QString::fromStdString(row[2].as<std::string>());
                info.kind = QString::fromStdString(row[3].as<std::string>());
                info.rawPath = QString::fromStdString(row[4].as<std::string>());
                info.offsetSec = row[5].as<double>();
                info.durationSec = row[6].as<double>();
                info.numChannels = row[7].as<int>();
                info.sampleRate = row[8].as<double>();
                parsed.append(info);
            }
            if (!parsed.isEmpty()) {
                mRecTracks = parsed;
            } else if (isStopped && mRecTracks.isEmpty()) {
                mRecTracks = parsed;
            }
        }

        if (scIsRec || !mRecTracks.isEmpty()) {
            mRecScAcked = true;
            if (mRecAckTimer)
                mRecAckTimer->stop();
        }

        if (isStopped) {
            mRecActive = false;
            mRecStopPending = false;
            if (mRecElapsedTimer)
                mRecElapsedTimer->stop();
            if (mRecAckTimer)
                mRecAckTimer->stop();
            emit multitrackRecordingChanged(false);
        } else {
            if (scIsRec) {
                mRecActive = true;
            } else if (mRecScAcked || mRecAckRetries >= 3) {
                mRecActive = false;
                if (mRecElapsedTimer)
                    mRecElapsedTimer->stop();
            }
        }
        updateRecUi();
    } catch (...) {
        if (isStopped) {
            mRecActive = false;
            mRecStopPending = false;
            updateRecUi();
        }
    }
}

QString PerfMixerWidget::buildExportFileName(const PerfRecTrackInfo& info) const {
    const QString idxStr = QString("%1").arg(info.takeIdx, 2, 10, QLatin1Char('0'));
    QString base = info.label;
    if (info.kind != QStringLiteral("master") && info.kind != QStringLiteral("voice")) {
        const QString prefix = mSymbolPromptPrefix.value(info.label);
        if (!prefix.isEmpty())
            base = prefix + QStringLiteral("_") + base;
    }
    base.replace(QRegularExpression(QStringLiteral("[^A-Za-z0-9_\\-]")), QStringLiteral("_"));
    if (base.isEmpty())
        base = QStringLiteral("track");
    return QString("%1_%2.wav").arg(idxStr, base);
}

QVector<PerfRecTrackInfo> PerfMixerWidget::collectAllSessionTracks(QJsonArray* outTranscripts) const {
    QVector<PerfRecTrackInfo> all = mRecTracks;
    int nextTakeIdx = 0;
    for (const PerfRecTrackInfo& t : all) {
        if (t.takeIdx >= nextTakeIdx)
            nextTakeIdx = t.takeIdx + 1;
    }

    if (!mRecSessionDir.isEmpty()) {
        // Fallback disk scan: recover any raw_*.wav SuperCollider recordings on disk not in mRecTracks
        QSet<QString> knownPaths;
        for (const PerfRecTrackInfo& t : all) {
            knownPaths.insert(QDir::cleanPath(t.rawPath).toLower());
        }
        QDir sessDir(mRecSessionDir);
        const QFileInfoList wavFiles = sessDir.entryInfoList(
            QStringList() << QStringLiteral("raw_*.wav"),
            QDir::Files,
            QDir::Name);
        for (const QFileInfo& fi : wavFiles) {
            const QString fname = fi.fileName();
            if (fname.startsWith(QStringLiteral("raw_voice_"), Qt::CaseInsensitive))
                continue;
            if (fi.size() <= 44)
                continue;
            const QString cleanPath = QDir::cleanPath(fi.absoluteFilePath());
            if (knownPaths.contains(cleanPath.toLower()))
                continue;
            knownPaths.insert(cleanPath.toLower());

            PerfRecTrackInfo info;
            info.takeIdx = nextTakeIdx++;
            QString base = fi.completeBaseName(); // e.g. raw_00_master_mix
            QRegularExpression rx(QStringLiteral("^raw_(\\d+)_(.+)$"));
            auto m = rx.match(base);
            if (m.hasMatch()) {
                info.label = m.captured(2);
            } else {
                info.label = base;
            }
            info.kind = (info.label == QStringLiteral("master_mix"))
                ? QStringLiteral("master")
                : QStringLiteral("track");
            info.id = (info.kind == QStringLiteral("master"))
                ? QStringLiteral("master_mix")
                : (QStringLiteral("disk:") + info.label);
            info.rawPath = cleanPath;
            info.offsetSec = 0.0;
            info.durationSec = 0.0;
            info.numChannels = 2;
            info.sampleRate = 48000.0;
            all.append(info);
        }

        const QString voiceManifestPath = QDir(mRecSessionDir).filePath(QStringLiteral("voice_track_manifest.json"));
        QFile vf(voiceManifestPath);
        if (vf.exists() && vf.open(QIODevice::ReadOnly)) {
            const QJsonDocument doc = QJsonDocument::fromJson(vf.readAll());
            vf.close();
            if (doc.isObject()) {
                const QJsonObject obj = doc.object();
                if (outTranscripts && obj.contains(QStringLiteral("transcripts")) && obj[QStringLiteral("transcripts")].isArray()) {
                    *outTranscripts = obj[QStringLiteral("transcripts")].toArray();
                }
                const QJsonArray takes = obj[QStringLiteral("takes")].toArray();
                for (const QJsonValue& v : takes) {
                    const QJsonObject tObj = v.toObject();
                    PerfRecTrackInfo info;
                    info.takeIdx = nextTakeIdx++;
                    info.id = tObj[QStringLiteral("id")].toString(QStringLiteral("voice:performer"));
                    info.label = tObj[QStringLiteral("label")].toString(QStringLiteral("performer_voice"));
                    info.kind = QStringLiteral("voice");
                    info.rawPath = tObj[QStringLiteral("raw_path")].toString();
                    info.offsetSec = tObj[QStringLiteral("offset_sec")].toDouble(0.0);
                    info.durationSec = tObj[QStringLiteral("duration_sec")].toDouble(0.0);
                    info.numChannels = tObj[QStringLiteral("num_channels")].toInt(1);
                    info.sampleRate = tObj[QStringLiteral("sample_rate")].toDouble(16000.0);
                    if (!info.rawPath.isEmpty())
                        all.append(info);
                }
            }
        }
    }
    return all;
}

void PerfMixerWidget::cleanupSessionBufferDir() {
    if (!mRecSessionDir.isEmpty()) {
        QDir dir(mRecSessionDir);
        if (dir.exists())
            dir.removeRecursively();
    }
    mRecSessionDir.clear();
    mRecTracks.clear();
    mRecBufferSaved = true;
    updateRecUi();
}

bool PerfMixerWidget::exportMultitrackToDirectory(const QString& destDir, QWidget* parent) {
    QDir outDir(destDir);
    if (!outDir.exists() && !outDir.mkpath(QStringLiteral("."))) {
        QMessageBox::critical(parent, tr("Export Failed"),
            tr("Could not create destination directory:\n%1").arg(destDir));
        return false;
    }

    // Collect valid raw tracks (SuperCollider voices + Master Mix + Performer Voice)
    // Skip zero-audio / silent ghost takes so we never pad silent takes with hundreds of MB of leading silence.
    QJsonArray voiceTranscripts;
    const QVector<PerfRecTrackInfo> allTracks = collectAllSessionTracks(&voiceTranscripts);
    QVector<PerfRecTrackInfo> validTracks;
    QJsonArray skippedSilentTracks;
    qint64 estimatedExportBytes = 0;
    for (const PerfRecTrackInfo& info : allTracks) {
        QFileInfo fi(info.rawPath);
        if (!fi.exists() || fi.size() <= 44)
            continue;
        if (!wavHasNonSilentAudio(info.rawPath)) {
            QJsonObject skipped;
            skipped["file"] = buildExportFileName(info);
            skipped["track_id"] = info.id;
            skipped["label"] = info.label;
            skipped["kind"] = info.kind;
            skipped["offset_sec"] = info.offsetSec;
            skipped["duration_sec"] = info.durationSec;
            skipped["reason"] = QStringLiteral("all_silence_raw");
            skippedSilentTracks.append(skipped);
            continue;
        }
        const double sr = (info.sampleRate > 0.0) ? info.sampleRate : 48000.0;
        const int ch = qBound(1, info.numChannels, 2);
        const qint64 silenceBytes = (info.offsetSec > 0.001)
            ? static_cast<qint64>(std::llround(info.offsetSec * sr)) * ch * 4LL
            : 0LL;
        estimatedExportBytes += fi.size() + silenceBytes;
        validTracks.append(info);
    }
    if (validTracks.isEmpty())
        return false;

    // Disk-space safety pre-check (64 MB headroom) so we never corrupt/truncate exports or lose raw buffers
    {
        QStorageInfo si(outDir);
        if (si.isValid() && si.isReady() && si.bytesAvailable() > 0) {
            const qint64 requiredBytes = estimatedExportBytes + (64LL * 1024 * 1024);
            if (si.bytesAvailable() < requiredBytes) {
                QMessageBox::critical(parent, tr("Insufficient Disk Space"),
                    tr("Cannot export multitrack WAV files to:\n%1\n\n"
                       "Estimated export size: %2 (%3 active track(s))\n"
                       "Available space: %4\n\n"
                       "Your raw multitrack buffer has been preserved at:\n%5")
                        .arg(destDir, formatBytesHuman(estimatedExportBytes))
                        .arg(validTracks.size())
                        .arg(formatBytesHuman(si.bytesAvailable()), mRecSessionDir));
                return false;
            }
        }
    }

    QProgressDialog progress(tr("Exporting time-aligned multitrack WAVs..."), tr("Cancel"), 0, validTracks.size(), parent);
    progress.setWindowTitle(tr("Saving Multitrack Recording"));
    progress.setWindowModality(Qt::ApplicationModal);
    progress.setMinimumDuration(0);
    progress.show();
    QApplication::processEvents();

    QJsonArray manifestTracks;
    int exportedCount = 0;
    QStringList failedFiles;

    for (int i = 0; i < validTracks.size(); ++i) {
        if (progress.wasCanceled())
            return false;

        const PerfRecTrackInfo& info = validTracks[i];
        const QString outFileName = buildExportFileName(info);
        const QString outFilePath = outDir.filePath(outFileName);

        progress.setLabelText(tr("Writing %1 (%2/%3)\nLeading silence: %4")
            .arg(outFileName)
            .arg(i + 1)
            .arg(validTracks.size())
            .arg(formatDurationMMSS(info.offsetSec)));
        progress.setValue(i);
        QApplication::processEvents();

        bool ok = false;
        if (info.offsetSec <= 0.001) {
            if (QFile::exists(outFilePath))
                QFile::remove(outFilePath);
            ok = QFile::copy(info.rawPath, outFilePath);
        } else {
            ok = prependSilenceToWav(info.rawPath, outFilePath, info.offsetSec, info.sampleRate > 0 ? info.sampleRate : 48000.0);
        }

        if (ok) {
            ++exportedCount;
            QJsonObject entry;
            entry["file"] = outFileName;
            entry["track_id"] = info.id;
            entry["label"] = info.label;
            entry["kind"] = info.kind;
            entry["offset_sec"] = info.offsetSec;
            entry["duration_sec"] = info.durationSec;
            entry["channels"] = info.numChannels;
            entry["sample_rate"] = info.sampleRate;
            manifestTracks.append(entry);
        } else {
            failedFiles << outFileName;
        }
    }

    progress.setValue(validTracks.size());
    progress.close();

    // Write manifest JSON for DAW / archive / thesis research reference
    QJsonObject manifest;
    manifest["exported_at"] = QDateTime::currentDateTime().toString(Qt::ISODate);
    manifest["alignment_mode"] = QStringLiteral("leading_silence_from_t0");
    manifest["tracks"] = manifestTracks;
    if (!skippedSilentTracks.isEmpty()) {
        manifest["skipped_silent_tracks"] = skippedSilentTracks;
    }

    // Preserve STT hardware/model provenance from voice_track_manifest.json if present
    if (!mRecSessionDir.isEmpty()) {
        QFile vmFile(QDir(mRecSessionDir).filePath(QStringLiteral("voice_track_manifest.json")));
        if (vmFile.exists() && vmFile.open(QIODevice::ReadOnly)) {
            const QJsonDocument vmDoc = QJsonDocument::fromJson(vmFile.readAll());
            vmFile.close();
            if (vmDoc.isObject() && vmDoc.object().contains(QStringLiteral("stt_metadata"))) {
                const QJsonObject sttMeta = vmDoc.object()[QStringLiteral("stt_metadata")].toObject();
                if (!sttMeta.isEmpty())
                    manifest["stt_provenance"] = sttMeta;
            }
        }

        const QString srcSeqTrace = QDir(mRecSessionDir).filePath(QStringLiteral("step_seq_trace.json"));
        if (QFileInfo::exists(srcSeqTrace)) {
            const QString dstSeqTrace = outDir.filePath(QStringLiteral("step_seq_trace.json"));
            if (QFile::exists(dstSeqTrace))
                QFile::remove(dstSeqTrace);
            if (QFile::copy(srcSeqTrace, dstSeqTrace)) {
                manifest["step_seq_trace_file"] = QStringLiteral("step_seq_trace.json");
            }
        }
    }

    if (!voiceTranscripts.isEmpty()) {
        manifest["transcripts"] = voiceTranscripts;

        // Also write a human-readable time-aligned transcript file
        QStringList tLines;
        for (const QJsonValue& tv : voiceTranscripts) {
            const QJsonObject to = tv.toObject();
            const double off = to[QStringLiteral("offset_sec")].toDouble(0.0);
            const QString txt = to[QStringLiteral("text")].toString();
            tLines << QString("[%1] %2").arg(formatDurationMMSS(off), txt);
        }
        QFile tf(outDir.filePath(QStringLiteral("performer_voice_transcript.txt")));
        if (tf.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
            tf.write(tLines.join(QStringLiteral("\n")).toUtf8());
            tf.close();
        }
    }
    QFile mf(outDir.filePath(QStringLiteral("multitrack_manifest.json")));
    if (mf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        mf.write(QJsonDocument(manifest).toJson(QJsonDocument::Indented));
        mf.close();
    }

    if (!failedFiles.isEmpty()) {
        QMessageBox::warning(parent, tr("Partial Multitrack Export"),
            tr("Exported %1 track(s) to:\n%2\n\nFailed to write:\n%3\n\n"
               "Your raw multitrack buffer was PRESERVED so no recordings are lost:\n%4")
                .arg(exportedCount)
                .arg(destDir, failedFiles.join(QStringLiteral("\n")), mRecSessionDir));
        // CRITICAL: Return false on partial failure so caller does NOT delete the raw buffer!
        return false;
    }

    return exportedCount > 0;
}

bool PerfMixerWidget::promptAndSaveMultitrackBuffer(QWidget* parent, bool isShutdown) {
    if (!hasPendingMultitrackRecordings())
        return false;

    QJsonArray voiceTranscripts;
    const QVector<PerfRecTrackInfo> allTracks = collectAllSessionTracks(&voiceTranscripts);

    qint64 totalBytes = 0;
    double maxEndSec = 0.0;
    QStringList trackLines;
    int validCount = 0;

    for (const PerfRecTrackInfo& info : allTracks) {
        QFileInfo fi(info.rawPath);
        if (!fi.exists() || fi.size() <= 44)
            continue;
        ++validCount;
        totalBytes += fi.size();
        maxEndSec = qMax(maxEndSec, info.offsetSec + info.durationSec);
        if (trackLines.size() < 12) {
            const QString offsetNote = (info.offsetSec > 0.05)
                ? tr("+%1 leading silence").arg(formatDurationMMSS(info.offsetSec))
                : tr("starts at 00:00");
            const QString extraTag = (info.kind == QStringLiteral("voice")) ? tr(" [mic]") : QString();
            trackLines << tr("• %1%2 (%3, %4s)")
                .arg(buildExportFileName(info), extraTag, offsetNote)
                .arg(info.durationSec, 0, 'f', 1);
        }
    }

    if (validCount == 0) {
        if (isShutdown)
            cleanupSessionBufferDir();
        return false;
    }

    if (validCount > trackLines.size()) {
        trackLines << tr("• ... and %1 more track(s)").arg(validCount - trackLines.size());
    }

    const QString msg = tr(
        "Would you like to save the multitrack performance recordings from this session?\n\n"
        "Captured Tracks (%1 total, ~%2 raw in buffer, performance span %3):\n%4\n\n"
        "Each track will be exported as a 32-bit float WAV with exact leading silence so all tracks line up at 00:00 in your DAW.\n"
        "%5"
    ).arg(validCount)
     .arg(formatBytesHuman(totalBytes))
     .arg(formatDurationMMSS(maxEndSec))
     .arg(trackLines.join(QStringLiteral("\n")))
     .arg(isShutdown
         ? tr("Clicking No will discard the temporary buffer files.")
         : tr("Buffer folder: %1").arg(mRecSessionDir));

    QMessageBox::StandardButton res = QMessageBox::question(
        parent,
        tr("Save Multitrack Recording"),
        msg,
        QMessageBox::Yes | QMessageBox::No,
        QMessageBox::Yes
    );

    if (res != QMessageBox::Yes) {
        if (isShutdown)
            cleanupSessionBufferDir();
        return false;
    }

    QSettings settings { QString::fromLatin1(kRecBufferSettingsOrg), QString::fromLatin1(kRecBufferSettingsApp) };
    QString defaultSaveBase = settings.value(QLatin1String(kRecLastSaveDirKey)).toString().trimmed();
    if (defaultSaveBase.isEmpty() || !QDir(defaultSaveBase).exists()) {
        defaultSaveBase = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
        if (defaultSaveBase.isEmpty())
            defaultSaveBase = QDir::homePath();
    }

    QString chosenBase = QFileDialog::getExistingDirectory(
        parent,
        tr("Select Folder to Save Multitrack WAV Recordings"),
        defaultSaveBase,
        QFileDialog::ShowDirsOnly | QFileDialog::DontResolveSymlinks
    );

    if (chosenBase.isEmpty()) {
        // User cancelled directory picker — if shutting down, keep buffer safe and inform them
        if (isShutdown) {
            QMessageBox::information(parent, tr("Multitrack Buffer Preserved"),
                tr("Export was cancelled. Your raw multitrack buffer files were kept at:\n%1").arg(mRecSessionDir));
        }
        return false;
    }

    settings.setValue(QLatin1String(kRecLastSaveDirKey), chosenBase);
    const QString stamp = QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd_HH-mm-ss"));
    const QString finalDir = QDir::cleanPath(chosenBase + QStringLiteral("/multitrack_") + stamp);

    if (exportMultitrackToDirectory(finalDir, parent)) {
        cleanupSessionBufferDir();
        QMessageBox::information(parent, tr("Multitrack Recording Saved"),
            tr("Saved %1 time-aligned multitrack WAV file(s) to:\n%2").arg(validCount).arg(finalDir));
        return true;
    }
    return false;
}

void PerfMixerWidget::prepareShutdownRecording() {
    if (mRecActive) {
        stopMultitrackRecording();
    }
}

void PerfMixerWidget::handleIdeShutdown() {
    if (mRecActive) {
        stopMultitrackRecording();
    }

    // Wait up to 2.5s for scsynth / sclang to finish closing all DiskOut buffers and send perfMixerRecStopped
    if (mRecStopPending) {
        int waitedMs = 0;
        while (mRecStopPending && waitedMs < 2500) {
            QApplication::processEvents();
            QThread::msleep(40);
            waitedMs += 40;
        }
        mRecStopPending = false;
    }

    if (hasPendingMultitrackRecordings()) {
        promptAndSaveMultitrackBuffer(nullptr, true);
    } else if (!mRecSessionDir.isEmpty() && !mRecBufferSaved) {
        cleanupSessionBufferDir();
    }
}

void PerfMixerWidget::showBufferLocationDialog(QWidget* parent) {
    QDialog dlg(parent ? parent : this);
    dlg.setWindowTitle(tr("Multitrack Recording Buffer Location"));
    dlg.setMinimumWidth(520);

    QVBoxLayout* lay = new QVBoxLayout(&dlg);
    QLabel* desc = new QLabel(tr(
        "Select where temporary multitrack audio buffers are written during a performance.\n"
        "Using a fast SSD with plenty of free space (such as D: or E:) avoids disk dropouts.\n"
        "Temporary buffers are exported with leading-silence sync or discarded at the end of a session."
    ));
    desc->setWordWrap(true);
    lay->addWidget(desc);

    QHBoxLayout* pathRow = new QHBoxLayout;
    QLineEdit* pathEdit = new QLineEdit(multitrackBufferDir());
    QPushButton* browseBtn = new QPushButton(tr("Browse..."));
    connect(browseBtn, &QPushButton::clicked, &dlg, [&dlg, pathEdit]() {
        QString picked = QFileDialog::getExistingDirectory(
            &dlg, tr("Select Multitrack Buffer Directory"), pathEdit->text(),
            QFileDialog::ShowDirsOnly | QFileDialog::DontResolveSymlinks);
        if (!picked.isEmpty())
            pathEdit->setText(QDir::cleanPath(picked));
    });
    pathRow->addWidget(pathEdit, 1);
    pathRow->addWidget(browseBtn);
    lay->addLayout(pathRow);

    // Quick-pick buttons for Drives D: and E: showing live free space
    QHBoxLayout* driveRow = new QHBoxLayout;
    const QStringList drives = { QStringLiteral("D:/"), QStringLiteral("E:/") };
    for (const QString& root : drives) {
        if (!QDir(root).exists())
            continue;
        QStorageInfo si(root);
        if (!si.isValid() || !si.isReady())
            continue;
        const QString target = QDir::cleanPath(root + QStringLiteral("sc-multitrack-buffer"));
        const QString label = tr("Use %1 (%2 free)").arg(target, formatBytesHuman(si.bytesAvailable()));
        QPushButton* dBtn = new QPushButton(label);
        connect(dBtn, &QPushButton::clicked, &dlg, [pathEdit, target]() {
            pathEdit->setText(target);
        });
        driveRow->addWidget(dBtn);
    }
    if (driveRow->count() > 0)
        lay->addLayout(driveRow);

    QDialogButtonBox* bb = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel);
    connect(bb, &QDialogButtonBox::accepted, &dlg, &QDialog::accept);
    connect(bb, &QDialogButtonBox::rejected, &dlg, &QDialog::reject);
    lay->addWidget(bb);

    if (dlg.exec() == QDialog::Accepted) {
        QString chosen = pathEdit->text().trimmed();
        if (!chosen.isEmpty())
            setMultitrackBufferDir(chosen);
    }
}

void PerfMixerWidget::syncVoiceUi() {
    if (mVoiceToggleBtn) {
        mVoiceToggleBtn->blockSignals(true);
        mVoiceToggleBtn->setChecked(mVoiceEnabled);
        mVoiceToggleBtn->setText(mVoiceEnabled ? tr("Voice: ON") : tr("Voice: OFF"));
        mVoiceToggleBtn->blockSignals(false);
    }
    if (mVoiceVolSlider) {
        mVoiceVolSlider->blockSignals(true);
        mVoiceVolSlider->setValue(static_cast<int>(std::round(mVoiceVolumeDb * 10.0f)));
        mVoiceVolSlider->blockSignals(false);
    }
    if (mVoiceDbLabel) {
        mVoiceDbLabel->setText(formatDb(mVoiceVolumeDb) + QStringLiteral(" dB"));
    }
    if (mVoiceInCombo) {
        mVoiceInCombo->blockSignals(true);
        int idx = mVoiceInCombo->findData(mVoiceInputChannel);
        if (idx >= 0)
            mVoiceInCombo->setCurrentIndex(idx);
        mVoiceInCombo->blockSignals(false);
    }
}

void PerfMixerWidget::setPerformerVoiceEnabled(bool enabled) {
    mVoiceEnabled = enabled;
    syncVoiceUi();
    sendLangRequest(QStringLiteral("perfMixerSetVoiceEnabled"), enabled ? QStringLiteral("1") : QStringLiteral("0"));
    if (enabled) {
        sendLangRequest(QStringLiteral("perfMixerSetVoiceInBus"), QString::number(mVoiceInputChannel));
        sendLangRequest(QStringLiteral("perfMixerSetVoiceGain"), QString::number(dbToAmp(mVoiceVolumeDb), 'f', 6));
    }
    emit performerVoiceStateChanged(mVoiceEnabled, mVoiceVolumeDb, mVoiceInputChannel);
}

void PerfMixerWidget::setPerformerVoiceVolumeDb(float db) {
    const float clamped = qBound(-60.0f, db, 12.0f);
    mVoiceVolumeDb = clamped;
    syncVoiceUi();
    const QString voiceId = QStringLiteral("voice:performer");
    if (mTracks.contains(voiceId)) {
        mTracks[voiceId].volumeDb = clamped;
        sendCoreOsc(mTracks[voiceId]);
        if (MixerChannelStrip* strip = mStripWidgets.value(voiceId, nullptr)) {
            strip->syncFromState(mTracks[voiceId], voiceId == mSelectedTrackId);
        }
    }
    sendLangRequest(QStringLiteral("perfMixerSetVoiceGain"), QString::number(dbToAmp(clamped), 'f', 6));
    emit performerVoiceStateChanged(mVoiceEnabled, mVoiceVolumeDb, mVoiceInputChannel);
}

void PerfMixerWidget::setPerformerVoiceInputChannel(int ch) {
    const int clamped = qMax(0, ch);
    mVoiceInputChannel = clamped;
    syncVoiceUi();
    sendLangRequest(QStringLiteral("perfMixerSetVoiceInBus"), QString::number(clamped));
    emit performerVoiceStateChanged(mVoiceEnabled, mVoiceVolumeDb, mVoiceInputChannel);
}

void PerfMixerWidget::handleVoiceStatePayload(const QString& yamlData) {
    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (!root || !root.IsSequence() || root.size() < 3)
            return;
        mVoiceEnabled = (root[0].as<int>() != 0);
        const float amp = root[1].as<float>();
        mVoiceVolumeDb = (amp <= 0.001f) ? -60.0f : qBound(-60.0f, 20.0f * std::log10(amp), 12.0f);
        mVoiceInputChannel = qMax(0, root[2].as<int>());
        syncVoiceUi();
        emit performerVoiceStateChanged(mVoiceEnabled, mVoiceVolumeDb, mVoiceInputChannel);
    } catch (...) {
    }
}

// ============================================================================
// PerfMixerDocklet
// ============================================================================

PerfMixerDocklet::PerfMixerDocklet(ScProcess* scLang, ScServer* scServer, QWidget* parent):
    Docklet(tr("Performance Mixer"), parent) {
    setAllowedAreas(Qt::BottomDockWidgetArea | Qt::TopDockWidgetArea);
    mMixerWidget = new PerfMixerWidget(scLang, scServer);
    mMixerWidget->setMinimumHeight(215);
    setWidget(mMixerWidget);
}

} // namespace ScIDE
