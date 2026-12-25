/*
    SuperCollider Qt IDE — AI Assist Widget
    Tabbed interface for sc-gen-rag integration.
*/

#include "ai_assist_widget.hpp"
#include "util/flow_layout.hpp"

#include <QDialog>
#include <QCheckBox>
#include <QScrollArea>
#include <QTreeWidget>
#include <QLineEdit>
#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QHeaderView>
#include <QMessageBox>
#include <QColor>
#include <QBrush>

class OpenRouterBrowserDialog : public QDialog {
public:
    class ModelItem : public QTreeWidgetItem {
    public:
        ModelItem(QTreeWidget* parent) : QTreeWidgetItem(parent) {}
        bool operator<(const QTreeWidgetItem& other) const override {
            int col = treeWidget()->sortColumn();
            if (col == 2) { // Context length
                return data(col, Qt::UserRole).toInt() < other.data(col, Qt::UserRole).toInt();
            } else if (col == 3 || col == 4) { // Prices
                return data(col, Qt::UserRole).toDouble() < other.data(col, Qt::UserRole).toDouble();
            } else if (col == 6) { // ZDR support
                return data(col, Qt::UserRole).toInt() < other.data(col, Qt::UserRole).toInt();
            }
            return QTreeWidgetItem::operator<(other);
        }
    };

    OpenRouterBrowserDialog(const QJsonArray& models, QWidget* parent = nullptr) 
        : QDialog(parent), mModels(models) 
    {
        setWindowTitle(tr("OpenRouter Model Browser"));
        resize(980, 620);

        QVBoxLayout* layout = new QVBoxLayout(this);

        QHBoxLayout* searchLayout = new QHBoxLayout;
        searchLayout->addWidget(new QLabel(tr("Search:")));
        mSearchBox = new QLineEdit;
        mSearchBox->setPlaceholderText(tr("Type to filter by name or ID..."));
        searchLayout->addWidget(mSearchBox, 1);

        mShowNonZdrCheck = new QCheckBox(tr("Show non-ZDR models (⚠ may retain/train prompts)"));
        mShowNonZdrCheck->setChecked(false);
        mShowNonZdrCheck->setToolTip(tr("By default, only Zero Data Retention (ZDR) models are shown.\nCheck to reveal models with 0 ZDR endpoints on OpenRouter (a confirmation warning will be shown if selected)."));
        searchLayout->addWidget(mShowNonZdrCheck);
        layout->addLayout(searchLayout);

        mTree = new QTreeWidget;
        mTree->setHeaderLabels({tr("Provider"), tr("Model"), tr("Context"), tr("Input ($/1M)"), tr("Output ($/1M)"), tr("Params"), tr("Privacy"), tr("ID")});
        mTree->setAlternatingRowColors(true);
        mTree->setSelectionBehavior(QAbstractItemView::SelectRows);
        mTree->setSelectionMode(QAbstractItemView::SingleSelection);
        mTree->setSortingEnabled(true);
        mTree->setRootIsDecorated(false); // Make it look like a flat table
        
        mTree->header()->resizeSection(0, 110);
        mTree->header()->resizeSection(1, 240);
        mTree->header()->resizeSection(2, 70);
        mTree->header()->resizeSection(3, 80);
        mTree->header()->resizeSection(4, 80);
        mTree->header()->resizeSection(5, 105);
        mTree->header()->resizeSection(6, 95);
        
        layout->addWidget(mTree);

        QHBoxLayout* btnLayout = new QHBoxLayout;
        btnLayout->addStretch();
        QPushButton* cancelBtn = new QPushButton(tr("Cancel"));
        QPushButton* selectBtn = new QPushButton(tr("Select"));
        selectBtn->setDefault(true);
        btnLayout->addWidget(cancelBtn);
        btnLayout->addWidget(selectBtn);
        layout->addLayout(btnLayout);

        connect(mSearchBox, &QLineEdit::textChanged, [this](const QString& text){
            populateTree(text);
        });
        connect(mShowNonZdrCheck, &QCheckBox::toggled, [this](bool) {
            populateTree(mSearchBox->text());
        });

        connect(cancelBtn, &QPushButton::clicked, this, &QDialog::reject);
        connect(selectBtn, &QPushButton::clicked, [this]() {
            acceptSelection();
        });
        connect(mTree, &QTreeWidget::itemDoubleClicked, [this](QTreeWidgetItem* item, int) {
            if (item) {
                acceptSelection();
            }
        });

        populateTree("");
        mTree->sortByColumn(0, Qt::AscendingOrder); // Default sort by Provider
    }

    QString selectedModelId() const { return mSelectedId; }

private:
    QTreeWidget* mTree;
    QLineEdit* mSearchBox;
    QCheckBox* mShowNonZdrCheck;
    QString mSelectedId;
    QJsonArray mModels;

    void populateTree(const QString& filter) {
        mTree->clear();

        QString f = filter.toLower();
        const bool showNonZdr = mShowNonZdrCheck && mShowNonZdrCheck->isChecked();

        for (const QJsonValue& val : mModels) {
            QJsonObject m = val.toObject();
            QString id = m["id"].toString();
            QString name = m["name"].toString();
            const bool zdrSupported = m.value("zdr_supported").toBool(true);
            const int zdrCount = m.value("zdr_endpoint_count").toInt(-1);

            if (!showNonZdr && !zdrSupported) {
                continue;
            }
            
            if (!f.isEmpty() && !id.toLower().contains(f) && !name.toLower().contains(f)) {
                continue;
            }

            QString provider = "Other";
            int slashIdx = id.indexOf('/');
            if (slashIdx > 0) {
                provider = id.left(slashIdx);
                provider[0] = provider[0].toUpper();
            }

            ModelItem* mItem = new ModelItem(mTree);
            mItem->setText(0, provider);
            mItem->setText(1, name);
            
            int ctx = m["context_length"].toInt();
            QString ctxStr = ctx >= 1000 ? QString::number(ctx / 1000) + "k" : QString::number(ctx);
            mItem->setText(2, ctxStr);
            mItem->setData(2, Qt::UserRole, ctx);
            
            double priceIn = m["price_in"].toDouble();
            double priceOut = m["price_out"].toDouble();
            mItem->setText(3, priceIn < 0 ? "Auto" : QString::number(priceIn, 'f', 2));
            mItem->setData(3, Qt::UserRole, priceIn);
            mItem->setText(4, priceOut < 0 ? "Auto" : QString::number(priceOut, 'f', 2));
            mItem->setData(4, Qt::UserRole, priceOut);

            QStringList capParts;
            QString rMode = m.value("reasoning_mode").toString("none");
            if (rMode == "effort") capParts << tr("Effort");
            else if (rMode == "budget") capParts << tr("Budget");
            else if (rMode == "toggle") capParts << tr("Toggle");
            else if (rMode == "mandatory") capParts << tr("Always On");
            if (m.value("supports_temperature").toBool(true)) capParts << tr("Temp");
            mItem->setText(5, capParts.isEmpty() ? tr("Fixed") : capParts.join(" + "));

            if (zdrSupported) {
                QString zdrLabel = (zdrCount > 0)
                    ? tr("ZDR (%1)").arg(zdrCount)
                    : tr("ZDR");
                mItem->setText(6, zdrLabel);
                mItem->setData(6, Qt::UserRole, zdrCount > 0 ? zdrCount : 1);
                mItem->setToolTip(6, tr("Zero Data Retention supported on OpenRouter."));
            } else {
                mItem->setText(6, tr("⚠ NO ZDR"));
                mItem->setData(6, Qt::UserRole, 0);
                mItem->setForeground(6, QBrush(QColor("#D97706")));
                mItem->setToolTip(6, tr("WARNING: This model has 0 Zero Data Retention endpoints on OpenRouter. Prompts may be retained or logged by upstream providers."));
            }

            mItem->setText(7, id);
            mItem->setData(0, Qt::UserRole, id);
            mItem->setData(1, Qt::UserRole, zdrSupported);
        }
    }

    void acceptSelection() {
        QTreeWidgetItem* item = mTree->currentItem();
        if (!item) {
            return;
        }
        const QString id = item->data(0, Qt::UserRole).toString();
        const bool zdrSupported = item->data(1, Qt::UserRole).toBool();
        if (!zdrSupported) {
            auto reply = QMessageBox::warning(
                this,
                tr("Non-ZDR Model Privacy Warning"),
                tr("The model '%1' does NOT support Zero Data Retention (ZDR) on OpenRouter.\n\n"
                   "Prompts, creative sessions, and any third-party source texts sent to this model "
                   "may be retained, logged, or reviewed by upstream providers.\n\n"
                   "Are you sure you want to select this non-ZDR model?").arg(id),
                QMessageBox::Yes | QMessageBox::No,
                QMessageBox::No
            );
            if (reply != QMessageBox::Yes) {
                return;
            }
        }
        mSelectedId = id;
        accept();
    }
};


#include "post_window.hpp"
#include "main_window.hpp"
#include "multi_editor.hpp"
#include "editor_box.hpp"
#include "code_editor/editor.hpp"
#include "prompt_nav_bar.hpp"
#include "../core/doc_manager.hpp"
#include "../core/main.hpp"
#include "../core/sc_process.hpp"
#include <QTextCursor>
#include <algorithm>
#include <limits>
#include <yaml-cpp/yaml.h>

#include <QApplication>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QScrollBar>
#include <QProgressBar>
#include <QFormLayout>
#include <QGridLayout>
#include <QInputDialog>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonArray>
#include <QTemporaryFile>
#include <QDateTime>
#include <QMenu>
#include <QSettings>
#include <QMessageBox>
#include <QDialog>
#include <QList>
#include <QPair>
#include <QTextBrowser>
#include <QGraphicsOpacityEffect>
#include <QFileDialog>
#include <QShortcut>
#include <QUuid>
#include <QVBoxLayout>
#include <QHBoxLayout>
#include <QRegularExpression>
#include <QProcessEnvironment>
#include <QSet>
#include <QThread>
#include <QRandomGenerator>


namespace ScIDE {

static QString shortOpenRouterModelName(const QString& modelId) {
    QString s = modelId.trimmed();
    int slash = s.indexOf('/');
    if (slash >= 0 && slash + 1 < s.length())
        s = s.mid(slash + 1);
    if (s.length() > 18)
        s = s.left(17) + QString::fromUtf8("\xE2\x80\xA6");
    return s;
}

static QString comboModelId(const QComboBox* combo) {
    if (!combo) return QString();
    int idx = combo->currentIndex();
    QString text = combo->currentText().trimmed();
    return (idx >= 0 && text == combo->itemText(idx))
               ? combo->itemData(idx).toString()
               : text;
}

static void fillOpenRouterCombo(QComboBox* combo, const QJsonArray& models, const QString& selectId) {
    if (!combo) return;
    combo->blockSignals(true);
    combo->clear();
    if (models.isEmpty()) {
        combo->addItem("openai/gpt-6-luna - $0.10/$0.50", "openai/gpt-6-luna");
        combo->addItem("openai/gpt-6.1-sol - $2.00/$10.00", "openai/gpt-6.1-sol");
    } else {
        for (const QJsonValue& v : models) {
            QJsonObject m = v.toObject();
            QString id = m["id"].toString();
            double priceIn = m["price_in"].toDouble();
            double priceOut = m["price_out"].toDouble();
            const bool zdrSupported = m.value("zdr_supported").toBool(true);
            QString label = QString("%1 - %2/%3%4")
                                .arg(id)
                                .arg(priceIn < 0 ? "Auto" : "$" + QString::number(priceIn, 'f', 2))
                                .arg(priceOut < 0 ? "Auto" : "$" + QString::number(priceOut, 'f', 2))
                                .arg(zdrSupported ? QString() : QStringLiteral(" [⚠ NO ZDR]"));
            combo->addItem(label, id);
        }
    }
    int idx = selectId.isEmpty() ? -1 : combo->findData(selectId);
    combo->setCurrentIndex(idx);
    if (idx < 0 && !selectId.isEmpty()) {
        combo->setEditText(selectId);
    }
    if (combo->lineEdit()) {
        combo->lineEdit()->setPlaceholderText(QObject::tr("Select an OpenRouter model..."));
    }
    combo->blockSignals(false);
}

class OpenRouterDefaultsDialog : public QDialog {
public:
    OpenRouterDefaultsDialog(const QJsonArray& models,
                             const QString& currentFast,
                             const QString& currentBetter,
                             QWidget* parent = nullptr,
                             const QString& title = QString(),
                             const QString& description = QString())
        : QDialog(parent), mModels(models)
    {
        setWindowTitle(title.isEmpty() ? tr("OpenRouter Default Slots") : title);
        resize(620, 180);

        QVBoxLayout* layout = new QVBoxLayout(this);
        QLabel* info = new QLabel(description.isEmpty()
            ? tr("Choose the default OpenRouter models for the Fast and Better quick-switch slots:")
            : description);
        info->setWordWrap(true);
        layout->addWidget(info);

        QFormLayout* form = new QFormLayout;

        auto makeSlotRow = [&](const QString& initialId, QComboBox*& outCombo) {
            QHBoxLayout* row = new QHBoxLayout;
            outCombo = new QComboBox;
            outCombo->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
            outCombo->setEditable(true);
            outCombo->setInsertPolicy(QComboBox::NoInsert);
            fillOpenRouterCombo(outCombo, mModels, initialId);
            row->addWidget(outCombo);

            QPushButton* browseBtn = new QPushButton(tr("Browse..."));
            browseBtn->setEnabled(!mModels.isEmpty());
            connect(browseBtn, &QPushButton::clicked, this, [this, outCombo]() {
                OpenRouterBrowserDialog dlg(mModels, this);
                if (dlg.exec() == QDialog::Accepted) {
                    QString id = dlg.selectedModelId();
                    if (!id.isEmpty()) {
                        int idx = outCombo->findData(id);
                        outCombo->setCurrentIndex(idx);
                        if (idx < 0) outCombo->setEditText(id);
                    }
                }
            });
            row->addWidget(browseBtn);
            return row;
        };

        form->addRow(tr("Fast slot:"), makeSlotRow(currentFast, mFastCombo));
        form->addRow(tr("Better slot:"), makeSlotRow(currentBetter, mBetterCombo));
        layout->addLayout(form);

        QHBoxLayout* btnLayout = new QHBoxLayout;
        QPushButton* resetBtn = new QPushButton(tr("Reset (Luna / Sol)"));
        connect(resetBtn, &QPushButton::clicked, this, [this]() {
            auto setCombo = [](QComboBox* combo, const QString& id) {
                int idx = combo->findData(id);
                combo->setCurrentIndex(idx);
                if (idx < 0) combo->setEditText(id);
            };
            setCombo(mFastCombo, QStringLiteral("openai/gpt-6-luna"));
            setCombo(mBetterCombo, QStringLiteral("openai/gpt-6.1-sol"));
        });
        btnLayout->addWidget(resetBtn);
        btnLayout->addStretch();

        QPushButton* cancelBtn = new QPushButton(tr("Cancel"));
        QPushButton* saveBtn = new QPushButton(tr("Save Defaults"));
        saveBtn->setDefault(true);
        connect(cancelBtn, &QPushButton::clicked, this, &QDialog::reject);
        connect(saveBtn, &QPushButton::clicked, this, &QDialog::accept);
        btnLayout->addWidget(cancelBtn);
        btnLayout->addWidget(saveBtn);
        layout->addLayout(btnLayout);
    }

    QString fastModelId() const { return comboModelId(mFastCombo); }
    QString betterModelId() const { return comboModelId(mBetterCombo); }

private:
    QJsonArray mModels;
    QComboBox* mFastCombo = nullptr;
    QComboBox* mBetterCombo = nullptr;
};

class XAppendPresetDialog : public QDialog {
public:
    static constexpr int RestoreBuiltInsResult = 2;

    XAppendPresetDialog(const QJsonArray& models,
                        const QString& initialName,
                        const QString& initialDesc,
                        const QJsonObject& initialModesJson,
                        const QJsonObject& capturedModesJson,
                        bool isNew,
                        QWidget* parent = nullptr)
        : QDialog(parent)
        , mModels(models)
        , mCapturedModesJson(capturedModesJson)
    {
        setWindowTitle(isNew ? tr("New X-Append Preset") : tr("Edit X-Append Preset"));
        resize(820, 360);

        QVBoxLayout* layout = new QVBoxLayout(this);

        QFormLayout* metaForm = new QFormLayout;
        mNameEdit = new QLineEdit(initialName);
        mNameEdit->setPlaceholderText(tr("e.g., Live Poetry Set, Budget Rehearsal..."));
        metaForm->addRow(tr("Preset Name:"), mNameEdit);

        mDescEdit = new QLineEdit(initialDesc);
        mDescEdit->setPlaceholderText(tr("Optional description / budget notes..."));
        metaForm->addRow(tr("Description:"), mDescEdit);
        layout->addLayout(metaForm);

        QGridLayout* grid = new QGridLayout;
        grid->setHorizontalSpacing(6);
        grid->setVerticalSpacing(6);
        grid->addWidget(new QLabel(tr("<b>Mode</b>")), 0, 0);
        grid->addWidget(new QLabel(tr("<b>Active Slot</b>")), 0, 1);
        grid->addWidget(new QLabel(tr("<b>Fast Model</b>")), 0, 2);
        grid->addWidget(new QLabel(tr("<b>Better Model</b>")), 0, 3);

        const QStringList modes = {
            QStringLiteral("append"),
            QStringLiteral("compose"),
            QStringLiteral("design"),
            QStringLiteral("generate")
        };

        auto makeModelPicker = [&](const QString& initId, QComboBox*& outCombo) {
            QWidget* w = new QWidget;
            QHBoxLayout* h = new QHBoxLayout(w);
            h->setContentsMargins(0, 0, 0, 0);
            h->setSpacing(3);

            outCombo = new QComboBox;
            outCombo->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
            outCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
            outCombo->setMinimumContentsLength(14);
            outCombo->setEditable(true);
            outCombo->setInsertPolicy(QComboBox::NoInsert);
            fillOpenRouterCombo(outCombo, mModels, initId);
            h->addWidget(outCombo, 1);

            QPushButton* browseBtn = new QPushButton(QStringLiteral("..."));
            browseBtn->setFixedWidth(26);
            browseBtn->setEnabled(!mModels.isEmpty());
            browseBtn->setToolTip(tr("Browse OpenRouter models..."));
            connect(browseBtn, &QPushButton::clicked, this, [this, outCombo]() {
                OpenRouterBrowserDialog dlg(mModels, this);
                if (dlg.exec() == QDialog::Accepted) {
                    const QString id = dlg.selectedModelId();
                    if (!id.isEmpty()) {
                        int idx = outCombo->findData(id);
                        outCombo->setCurrentIndex(idx);
                        if (idx < 0) outCombo->setEditText(id);
                    }
                }
            });
            h->addWidget(browseBtn);
            return w;
        };

        for (int i = 0; i < modes.size(); ++i) {
            const QString& m = modes[i];
            const int row = i + 1;

            QLabel* modeLbl = new QLabel(m.left(1).toUpper() + m.mid(1));
            modeLbl->setStyleSheet("font-weight: bold;");
            grid->addWidget(modeLbl, row, 0);

            QComboBox* slotCombo = new QComboBox;
            slotCombo->addItem(tr("Fast"), 0);
            slotCombo->addItem(tr("Better"), 1);
            slotCombo->addItem(tr("Global"), -1);
            grid->addWidget(slotCombo, row, 1);

            QComboBox* fastCombo = nullptr;
            QComboBox* betterCombo = nullptr;
            grid->addWidget(makeModelPicker(QStringLiteral("openai/gpt-6-luna"), fastCombo), row, 2);
            grid->addWidget(makeModelPicker(QStringLiteral("openai/gpt-6.1-sol"), betterCombo), row, 3);

            mRows.insert(m, { slotCombo, fastCombo, betterCombo });
        }
        grid->setColumnStretch(2, 1);
        grid->setColumnStretch(3, 1);
        layout->addLayout(grid);

        loadModesJson(initialModesJson);

        QHBoxLayout* btnLayout = new QHBoxLayout;
        QPushButton* captureBtn = new QPushButton(tr("Capture Current Modes"));
        captureBtn->setToolTip(tr("Fill all 4 mode rows from the current X-Append tab state"));
        connect(captureBtn, &QPushButton::clicked, this, [this]() {
            loadModesJson(mCapturedModesJson);
        });
        btnLayout->addWidget(captureBtn);

        QPushButton* restoreBtn = new QPushButton(tr("Restore Built-in Presets"));
        restoreBtn->setToolTip(tr("Restore the benchmark-tuned Budget, Balanced, Audacious, and Speed / Live presets"));
        connect(restoreBtn, &QPushButton::clicked, this, [this]() {
            if (QMessageBox::question(
                    this,
                    tr("Restore Built-in Presets"),
                    tr("Restore the 4 benchmark-tuned built-in presets (Budget, Balanced, Audacious, Speed / Live)?\n"
                       "Any custom presets with different names will be kept."),
                    QMessageBox::Yes | QMessageBox::No) == QMessageBox::Yes) {
                done(RestoreBuiltInsResult);
            }
        });
        btnLayout->addWidget(restoreBtn);

        btnLayout->addStretch();

        QPushButton* cancelBtn = new QPushButton(tr("Cancel"));
        QPushButton* saveBtn = new QPushButton(tr("Save Preset"));
        saveBtn->setDefault(true);
        connect(cancelBtn, &QPushButton::clicked, this, &QDialog::reject);
        connect(saveBtn, &QPushButton::clicked, this, [this]() {
            if (mNameEdit->text().trimmed().isEmpty()) {
                QMessageBox::warning(this, tr("Missing Name"), tr("Please enter a preset name."));
                mNameEdit->setFocus();
                return;
            }
            accept();
        });
        btnLayout->addWidget(cancelBtn);
        btnLayout->addWidget(saveBtn);
        layout->addLayout(btnLayout);
    }

    QString presetName() const { return mNameEdit->text().trimmed(); }
    QString presetDescription() const { return mDescEdit->text().trimmed(); }

    QJsonObject modesJson() const {
        QJsonObject out;
        for (auto it = mRows.constBegin(); it != mRows.constEnd(); ++it) {
            QJsonObject mObj;
            mObj["active_slot"] = it.value().slotCombo->currentData().toInt();
            QString fastId = comboModelId(it.value().fastCombo);
            QString betterId = comboModelId(it.value().betterCombo);
            if (fastId.isEmpty()) fastId = QStringLiteral("openai/gpt-6-luna");
            if (betterId.isEmpty()) betterId = QStringLiteral("openai/gpt-6.1-sol");
            mObj["fast_model"] = fastId;
            mObj["better_model"] = betterId;
            out[it.key()] = mObj;
        }
        return out;
    }

private:
    struct ModeRowWidgets {
        QComboBox* slotCombo = nullptr;
        QComboBox* fastCombo = nullptr;
        QComboBox* betterCombo = nullptr;
    };

    void loadModesJson(const QJsonObject& modesObj) {
        for (auto it = mRows.begin(); it != mRows.end(); ++it) {
            const QJsonObject mObj = modesObj.value(it.key()).toObject();
            const int slot = mObj.value("active_slot").toInt(0);
            int slotIdx = it.value().slotCombo->findData((slot == 0 || slot == 1 || slot == -1) ? slot : 0);
            if (slotIdx >= 0) it.value().slotCombo->setCurrentIndex(slotIdx);

            auto applyComboId = [](QComboBox* combo, const QString& id) {
                if (id.isEmpty()) return;
                int idx = combo->findData(id);
                combo->setCurrentIndex(idx);
                if (idx < 0) combo->setEditText(id);
            };
            applyComboId(it.value().fastCombo, mObj.value("fast_model").toString().trimmed());
            applyComboId(it.value().betterCombo, mObj.value("better_model").toString().trimmed());
        }
    }

    QJsonArray mModels;
    QJsonObject mCapturedModesJson;
    QLineEdit* mNameEdit = nullptr;
    QLineEdit* mDescEdit = nullptr;
    QMap<QString, ModeRowWidgets> mRows;
};

// SystemMessageDialog removed — replaced by reusable openSysMessageEditor()

AiAssistWidget::AiAssistWidget(PostWindow* postWindow, QWidget* parent)
    : QWidget(parent)
    , mPostWindow(postWindow)
    , mLastActiveDocument(nullptr)
    , mCurrentProcess(nullptr)
{
    mErrorCheckTimer = new QTimer(this);
    mErrorCheckTimer->setSingleShot(true);
    connect(mErrorCheckTimer, &QTimer::timeout, this, &AiAssistWidget::onErrorCheckTimeout);

    mXPostErrorFixTimer = new QTimer(this);
    mXPostErrorFixTimer->setSingleShot(true);
    connect(mXPostErrorFixTimer, &QTimer::timeout, this, &AiAssistWidget::onMainServerErrorAutoFix);

    QVBoxLayout* mainLayout = new QVBoxLayout(this);
    mainLayout->setContentsMargins(0, 0, 0, 0);
    mainLayout->setSpacing(2);

    mTopControlsWidget = new QWidget(this);
    QVBoxLayout* topControlsLayout = new QVBoxLayout(mTopControlsWidget);
    topControlsLayout->setContentsMargins(0, 0, 0, 0);
    topControlsLayout->setSpacing(2);

    QButtonGroup* providerGroup = new QButtonGroup(this);

    // === Row 1: Direct provider model selector ===
    QHBoxLayout* row1 = new QHBoxLayout;
    row1->setContentsMargins(4, 2, 4, 0);
    row1->setSpacing(4);

    mProviderDirectRadio = new QRadioButton(tr("Direct:"));
    mProviderDirectRadio->setObjectName(QStringLiteral("aiProviderDirectRadio"));
    providerGroup->addButton(mProviderDirectRadio);
    row1->addWidget(mProviderDirectRadio);
    
    mModelCombo = new QComboBox;
    mModelCombo->setObjectName(QStringLiteral("aiDirectModelCombo"));
    mModelCombo->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
    mModelCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mModelCombo->setMinimumContentsLength(12);
    row1->addWidget(mModelCombo);
    connect(mModelCombo, &QComboBox::currentTextChanged, this, &AiAssistWidget::onModelChanged);

    topControlsLayout->addLayout(row1);

    // === Row 1b: OpenRouter model selector (Fast / Better slots) ===
    initXModeModelOverrides();
    loadOpenRouterDefaults();

    QHBoxLayout* row1b = new QHBoxLayout;
    row1b->setContentsMargins(4, 0, 4, 0);
    row1b->setSpacing(4);

    mProviderOpenRouterRadio = new QRadioButton(tr("OR:"));
    mProviderOpenRouterRadio->setObjectName(QStringLiteral("aiProviderOpenRouterRadio"));
    mProviderOpenRouterRadio->setChecked(true);
    providerGroup->addButton(mProviderOpenRouterRadio);
    row1b->addWidget(mProviderOpenRouterRadio);

    QButtonGroup* orSlotGroup = new QButtonGroup(this);
    orSlotGroup->setExclusive(true);

    QString slotBtnStyle =
        "QPushButton { padding: 2px 6px; font-size: 11px; border: 1px solid #555; border-radius: 3px; }"
        "QPushButton:checked { background-color: #2980b9; color: white; border-color: #3498db; font-weight: bold; }";

    mOpenRouterFastBtn = new QPushButton(tr("Fast"));
    mOpenRouterFastBtn->setObjectName(QStringLiteral("aiOpenRouterFastBtn"));
    mOpenRouterFastBtn->setCheckable(true);
    mOpenRouterFastBtn->setChecked(true);
    mOpenRouterFastBtn->setStyleSheet(slotBtnStyle);
    orSlotGroup->addButton(mOpenRouterFastBtn, 0);
    row1b->addWidget(mOpenRouterFastBtn);

    mOpenRouterBetterBtn = new QPushButton(tr("Better"));
    mOpenRouterBetterBtn->setObjectName(QStringLiteral("aiOpenRouterBetterBtn"));
    mOpenRouterBetterBtn->setCheckable(true);
    mOpenRouterBetterBtn->setStyleSheet(slotBtnStyle);
    orSlotGroup->addButton(mOpenRouterBetterBtn, 1);
    row1b->addWidget(mOpenRouterBetterBtn);

    mOpenRouterCombo = new QComboBox;
    mOpenRouterCombo->setObjectName(QStringLiteral("aiOpenRouterModelCombo"));
    mOpenRouterCombo->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
    mOpenRouterCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mOpenRouterCombo->setMinimumContentsLength(12);
    mOpenRouterCombo->setEditable(true);
    mOpenRouterCombo->setInsertPolicy(QComboBox::NoInsert);
    // Seed with the default Fast / Better models so it's usable while fetching
    fillOpenRouterCombo(mOpenRouterCombo, QJsonArray(), mOpenRouterFastModel);
    mOpenRouterCombo->setToolTip(tr("OpenRouter model for the active Fast/Better slot\nRequires OPENROUTER_API_KEY in API settings.\nSelecting a model here automatically switches to OpenRouter."));
    row1b->addWidget(mOpenRouterCombo);

    mOpenRouterBrowseBtn = new QPushButton(tr("Browse..."));
    mOpenRouterBrowseBtn->setToolTip(tr("Browse all OpenRouter models"));
    row1b->addWidget(mOpenRouterBrowseBtn);

    mOpenRouterDefaultsBtn = new QPushButton(tr("Defaults..."));
    mOpenRouterDefaultsBtn->setToolTip(tr("Define default Fast and Better models from OpenRouter choices"));
    row1b->addWidget(mOpenRouterDefaultsBtn);

    updateOpenRouterSlotTooltips();

    connect(mOpenRouterFastBtn, &QPushButton::clicked, this, [this]() {
        selectOpenRouterSlot(0, true);
    });
    connect(mOpenRouterBetterBtn, &QPushButton::clicked, this, [this]() {
        selectOpenRouterSlot(1, true);
    });

    // Auto-switch provider radio when user interacts with either combo.
    // QComboBox::activated is emitted only for user picks (never for
    // programmatic changes such as session restore), and — unlike
    // currentIndexChanged — it also fires when the user re-picks the item that
    // is already current. That matters for the OR combo: after the model list
    // is loaded, picking the visible item would otherwise never flip the radio.
    connect(mModelCombo, QOverload<int>::of(&QComboBox::activated),
            this, [this](int) {
        mProviderDirectRadio->setChecked(true);
    });

    connect(mOpenRouterCombo, QOverload<int>::of(&QComboBox::activated),
            this, [this](int index) {
        if (index >= 0) {
            mProviderOpenRouterRadio->setChecked(true);
        }
    });

    connect(mOpenRouterCombo, QOverload<int>::of(&QComboBox::currentIndexChanged),
            this, [this](int index) {
        if (index >= 0) {
            mProviderOpenRouterRadio->setChecked(true);
        }
        QString selected = comboModelId(mOpenRouterCombo);
        if (!selected.isEmpty()) {
            if (mActiveOpenRouterSlot == 0) mOpenRouterFastModel = selected;
            else mOpenRouterBetterModel = selected;
            updateOpenRouterSlotTooltips();
        }
        onOpenRouterModelChanged(index);
    });

    // Also auto-switch when user types in the editable OR combo and store in active slot
    connect(mOpenRouterCombo->lineEdit(), &QLineEdit::textEdited, this, [this](const QString& text) {
        mProviderOpenRouterRadio->setChecked(true);
        QString trimmed = text.trimmed();
        if (mActiveOpenRouterSlot == 0) mOpenRouterFastModel = trimmed;
        else mOpenRouterBetterModel = trimmed;
        updateOpenRouterSlotTooltips();
        updateParameterControlsForActiveModel();
    });

    connect(mOpenRouterBrowseBtn, &QPushButton::clicked,
            this, &AiAssistWidget::onOpenRouterBrowseClicked);
    connect(mOpenRouterDefaultsBtn, &QPushButton::clicked,
            this, &AiAssistWidget::onOpenRouterDefaultsClicked);

    topControlsLayout->addLayout(row1b);

    // === Row 1c: Shared Active Model Parameters (Temperature + Thinking/Reasoning) ===
    QHBoxLayout* row1c = new QHBoxLayout;
    row1c->setContentsMargins(4, 0, 4, 0);
    row1c->setSpacing(4);

    mTempTitleLabel = new QLabel(tr("T:"));
    mTempTitleLabel->setStyleSheet("font-size: 11px;");
    row1c->addWidget(mTempTitleLabel);

    mTempSlider = new QSlider(Qt::Horizontal);
    mTempSlider->setObjectName(QStringLiteral("aiTempSlider"));
    mTempSlider->setRange(0, 20);
    mTempSlider->setValue(7);
    mTempSlider->setFixedWidth(66);
    row1c->addWidget(mTempSlider);

    mTempLabel = new QLabel(tr("0.7"));
    mTempLabel->setObjectName(QStringLiteral("aiTempLabel"));
    mTempLabel->setFixedWidth(26);
    mTempLabel->setStyleSheet("font-size: 11px;");
    row1c->addWidget(mTempLabel);
    connect(mTempSlider, &QSlider::valueChanged, this, &AiAssistWidget::onTemperatureSliderChanged);

    row1c->addSpacing(6);
    mThinkingTitleLabel = new QLabel(tr("Think:"));
    mThinkingTitleLabel->setStyleSheet("font-size: 11px;");
    row1c->addWidget(mThinkingTitleLabel);

    mThinkingCombo = new QComboBox;
    mThinkingCombo->setObjectName(QStringLiteral("aiThinkingCombo"));
    mThinkingCombo->setSizeAdjustPolicy(QComboBox::AdjustToContents);
    mThinkingCombo->setMinimumWidth(78);
    mThinkingCombo->addItem(tr("Off"), QStringLiteral("budget:0"));
    mThinkingCombo->addItem(tr("1k"), QStringLiteral("budget:1024"));
    mThinkingCombo->addItem(tr("4k"), QStringLiteral("budget:4096"));
    mThinkingCombo->addItem(tr("8k"), QStringLiteral("budget:8192"));
    mThinkingCombo->addItem(tr("16k"), QStringLiteral("budget:16384"));
    mThinkingCombo->setToolTip(tr("Reasoning effort or thinking token budget for the active model."));
    row1c->addWidget(mThinkingCombo);
    connect(mThinkingCombo, QOverload<int>::of(&QComboBox::currentIndexChanged),
            this, &AiAssistWidget::onThinkingComboChanged);

    row1c->addSpacing(6);
    mParamInfoLabel = new QLabel;
    mParamInfoLabel->setObjectName(QStringLiteral("aiParamInfoLabel"));
    mParamInfoLabel->setStyleSheet("color: #888; font-size: 10px;");
    mParamInfoLabel->setSizePolicy(QSizePolicy::Ignored, QSizePolicy::Fixed);
    row1c->addWidget(mParamInfoLabel, 1);

    topControlsLayout->addLayout(row1c);

    // Refresh parameter controls whenever the user switches between Direct and OpenRouter
    connect(mProviderDirectRadio, &QRadioButton::toggled, this, [this](bool checked) {
        if (checked) updateParameterControlsForActiveModel();
    });
    connect(mProviderOpenRouterRadio, &QRadioButton::toggled, this, [this](bool checked) {
        if (checked) updateParameterControlsForActiveModel();
    });

    // === Row 2: Utility actions ===
    QHBoxLayout* row2 = new QHBoxLayout;
    row2->setContentsMargins(4, 0, 4, 0);
    row2->setSpacing(4);

    mPromptHistoryBtn = new QPushButton(tr("History"));
    mPromptHistoryBtn->setToolTip(tr("View prompt history for this session."));
    connect(mPromptHistoryBtn, &QPushButton::clicked, this, &AiAssistWidget::onPromptHistoryClicked);
    row2->addWidget(mPromptHistoryBtn);

    mImportSessionBtn = new QPushButton(tr("Import"));
    mImportSessionBtn->setToolTip(tr("Load a previous AI session (.ai-session.json)."));
    connect(mImportSessionBtn, &QPushButton::clicked, this, &AiAssistWidget::onImportSessionClicked);
    row2->addWidget(mImportSessionBtn);

    mBootupBtn = new QPushButton(tr("Audio"));
    mBootupBtn->setToolTip(tr("Open the SuperCollider audio bootstrap script to select output devices."));
    connect(mBootupBtn, &QPushButton::clicked, this, &AiAssistWidget::onBootupClicked);
    row2->addWidget(mBootupBtn);

    mApiKeysBtn = new QPushButton(tr("API"));
    mApiKeysBtn->setToolTip(tr("Manage LLM API Keys for the SC agent."));
    connect(mApiKeysBtn, &QPushButton::clicked, this, &AiAssistWidget::onApiKeysClicked);
    row2->addWidget(mApiKeysBtn);

    row2->addStretch();

    mStatusBtn = new QPushButton;
    mStatusBtn->setFlat(true);
    mStatusBtn->setStyleSheet("QPushButton { color: #aaa; font-size: 10px; padding: 0px 4px; border: none; }"
                              "QPushButton:hover { color: white; }");
    mStatusBtn->setToolTip(tr("Click to view full status message."));
    connect(mStatusBtn, &QPushButton::clicked, this, &AiAssistWidget::onStatusClicked);
    row2->addWidget(mStatusBtn);

    QVBoxLayout* queueCancelCol = new QVBoxLayout;
    queueCancelCol->setContentsMargins(0, 0, 0, 0);
    queueCancelCol->setSpacing(2);

    mQueueBtn = new QPushButton(tr("Queue"));
    mQueueBtn->setToolTip(tr("View active and queued prompts, their current status, and cancel individual queued items."));
    mQueueBtn->setStyleSheet(
        "QPushButton { background-color: #2c3e50; color: #bdc3c7; font-size: 9px; padding: 1px 8px; border-radius: 3px; border: 1px solid #444; }"
        "QPushButton:hover { background-color: #34495e; color: white; }");
    connect(mQueueBtn, &QPushButton::clicked, this, &AiAssistWidget::onQueueClicked);
    queueCancelCol->addWidget(mQueueBtn);

    mCancelBtn = new QPushButton(tr("Cancel"));
    mCancelBtn->setToolTip(tr("Cancel the currently running AI prompt and clear all queued requests."));
    mCancelBtn->setEnabled(false);
    mCancelBtn->setStyleSheet(
        "QPushButton { background-color: #c0392b; color: white; font-weight: bold; font-size: 10px; padding: 2px 8px; border-radius: 3px; border: none; }"
        "QPushButton:hover { background-color: #e74c3c; }"
        "QPushButton:disabled { background-color: transparent; color: #555; border: 1px solid #444; font-weight: normal; }");
    connect(mCancelBtn, &QPushButton::clicked, this, &AiAssistWidget::onCancelClicked);
    queueCancelCol->addWidget(mCancelBtn);

    row2->addLayout(queueCancelCol);

    mPanicResetBtn = new QPushButton(tr("PANIC RESET"));
    mPanicResetBtn->setToolTip(tr(
        "Performance Panic Reset: immediately silences all SuperCollider audio, frees Ndefs/Pbindefs/Design synths/GUI windows,\n"
        "clears the active editor document and AI composition state for a clean slate.\n"
        "Keeps the AI daemon, parallel validation server, audio server, MIDI preference, and STT dictation running."));
    mPanicResetBtn->setStyleSheet(
        "QPushButton { background-color: #b71c1c; color: #ffffff; font-weight: bold; font-size: 10px; "
        "padding: 4px 8px; border-radius: 3px; border: 1px solid #ef5350; }"
        "QPushButton:hover { background-color: #d32f2f; border-color: #ff8a80; }"
        "QPushButton:pressed { background-color: #8e0000; }");
    connect(mPanicResetBtn, &QPushButton::clicked, this, &AiAssistWidget::onPerformancePanicResetClicked);
    row2->addWidget(mPanicResetBtn);

    topControlsLayout->addLayout(row2);

    // === Row 3: Session cost, eco, context, wait ===
    QHBoxLayout* row3 = new QHBoxLayout;
    row3->setContentsMargins(4, 0, 4, 0);
    row3->setSpacing(4);

    mSessionStatsBtn = new QPushButton(tr("$0.00"));
    mSessionStatsBtn->setToolTip(tr("Session cost — click for breakdown per model."));
    mSessionStatsBtn->setStyleSheet("QPushButton { padding: 1px 4px; }");
    connect(mSessionStatsBtn, &QPushButton::clicked, this, &AiAssistWidget::onSessionStatsClicked);
    row3->addWidget(mSessionStatsBtn);

    mSustainabilityBtn = new QPushButton(tr("i"));
    mSustainabilityBtn->setFixedSize(18, 18);
    mSustainabilityBtn->setToolTip(tr("View Eco-Impact metric definitions (Energy, GWP, ADPe, PE, WCF)"));
    mSustainabilityBtn->setStyleSheet("QPushButton { color: white; background-color: #2980b9; border-radius: 9px; font-weight: bold; font-size: 10px; }");
    connect(mSustainabilityBtn, &QPushButton::clicked, this, &AiAssistWidget::onSustainabilityClicked);
    row3->addWidget(mSustainabilityBtn);

    mEcoLabel = new QPushButton(tr("Eco: --"));
    mEcoLabel->setToolTip(tr("Environmental impact — click for details."));
    mEcoLabel->setStyleSheet(
        "QPushButton { background-color: #27ae60; color: white; padding: 1px 5px; border-radius: 3px; border: none; font-size: 10px; }"
        "QPushButton:hover { background-color: #2ecc71; }");
    connect(mEcoLabel, &QPushButton::clicked, this, &AiAssistWidget::onSustainabilityClicked);
    row3->addWidget(mEcoLabel);

    row3->addStretch();

    mContextLabel = new QLabel(tr("Ctx: 0k"));
    mContextLabel->setStyleSheet("color: #7f8c8d; font-size: 10px;");
    row3->addWidget(mContextLabel);

    mContextBar = new QProgressBar;
    mContextBar->setRange(0, 100);
    mContextBar->setValue(0);
    mContextBar->setFixedHeight(6);
    mContextBar->setFixedWidth(60);
    mContextBar->setTextVisible(false);
    mContextBar->setStyleSheet("QProgressBar { background-color: #2c3e50; border: none; border-radius: 3px; } "
                               "QProgressBar::chunk { background-color: #3498db; border-radius: 3px; }");
    mContextBar->setToolTip(tr("Cumulative context token usage for this session.\n"
                               "This tracks total tokens consumed across all calls.\n"
                               "Individual calls are sent independently to the API,\n"
                               "so exceeding 100%% does not block further generation\n"
                               "but may indicate heavy session usage."));
    row3->addWidget(mContextBar);

    mTotalWaitLabel = new QLabel(tr("Wait: 0.0s"));
    mTotalWaitLabel->setToolTip(tr("Total time spent waiting for LLM responses this session."));
    mTotalWaitLabel->setStyleSheet("QLabel { color: #f39c12; font-size: 10px; }");
    row3->addWidget(mTotalWaitLabel);

    topControlsLayout->addLayout(row3);
    mainLayout->addWidget(mTopControlsWidget);

    // Boot / STT loading banner (shown while AI daemon or Whisper STT is initializing)
    mBootLoadingBanner = new QLabel(tr("\u23F3 Starting AI daemon..."));
    mBootLoadingBanner->setWordWrap(false);
    mBootLoadingBanner->setStyleSheet(
        "QLabel { background-color: #2b3036; color: #e2e8f0; border: 1px solid #475569; "
        "border-radius: 3px; padding: 3px 8px; font-size: 10px; font-weight: bold; }");
    mainLayout->addWidget(mBootLoadingBanner);

    // Tab widget
    mTabWidget = new QTabWidget;
    mainLayout->addWidget(mTabWidget);

    createTabs();
    setLayout(mainLayout);
    updateBootLoadingState(tr("Starting AI daemon..."));

    // Fetch models and config synchronously on startup (after all UI elements exist)
    QProcess modelProc;
    modelProc.setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList modelArgs;
    modelArgs << backendScriptPath() << "list_models" << "{}";
    modelProc.start(pythonPath(), modelArgs);
    if (modelProc.waitForFinished(15000)) {
        QJsonDocument doc = QJsonDocument::fromJson(modelProc.readAllStandardOutput());
        if (!doc.isNull() && doc.isObject()) {
            QJsonObject res = doc.object();
            QJsonObject info = res["models_info"].toObject();
            for (const QString& key : info.keys()) {
                mModelConfig.insert(key, info[key].toObject());
                mModelCombo->addItem(key);
            }
        }
    }

    // Safety net: if process fails or JSON is invalid, ensure combo box is usable
    if (mModelCombo->count() == 0) {
        mModelCombo->addItem("gemini/gemini-3.8-flash");
        mModelCombo->addItem("gemini/gemini-3.1-pro-preview");
        mModelCombo->addItem("ollama/qwen3:4b");
        mModelCombo->addItem("anthropic/claude-3-7-sonnet");
        mModelCombo->addItem("openai/gpt-4o");
        mModelCombo->addItem("deepseek/deepseek-chat");
    }

    updateParameterControlsForActiveModel();
    
    // NOTE: init_session and initial stats fetch are deferred to connectDocumentSignals()
    // where the real active document is known (avoids orphaned/wrong session logs).
    
    // Start the persistent daemon and parallel validation server
    startDaemon();
    startValidationServer();
}

AiAssistWidget::~AiAssistWidget() {
    stopValidationServer();
    if (mDaemonProcess) {
        if (mDaemonProcess->state() == QProcess::Running) {
            QJsonObject cmd;
            cmd["command"] = QStringLiteral("stop_dictation");
            QJsonDocument jsonDoc(cmd);
            mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
            
            mDaemonProcess->closeWriteChannel();
            
            if (!mDaemonProcess->waitForFinished(3000)) {
                mDaemonProcess->kill();
                mDaemonProcess->waitForFinished(1000);
            }
        }
        delete mDaemonProcess;
    }
}

QString AiAssistWidget::currentModelKey() const {
    if (mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked()) {
        // If the edit text still matches the selected list item, use its data (ID).
        // Otherwise the user typed/edited the text manually (e.g. a raw ID such as
        // "~google/gemini-flash-latest"), so use the typed text. Note that typing in an
        // editable QComboBox does NOT change currentIndex, so checking the index alone
        // would silently send the previously selected model instead.
        QString orKey = comboModelId(mOpenRouterCombo);
        if (!orKey.isEmpty())
            return "openrouter:" + orKey;
    }
    return mModelCombo->currentText();
}

void AiAssistWidget::updateOpenRouterSlotTooltips() {
    if (mOpenRouterFastBtn) {
        mOpenRouterFastBtn->setToolTip(
            tr("Fast slot: %1\nClick to switch to the Fast OpenRouter model.").arg(mOpenRouterFastModel));
    }
    if (mOpenRouterBetterBtn) {
        mOpenRouterBetterBtn->setToolTip(
            tr("Better slot: %1\nClick to switch to the Better OpenRouter model.").arg(mOpenRouterBetterModel));
    }
}

void AiAssistWidget::applyOpenRouterModelToCombo(const QString& modelId, bool triggerModelChanged) {
    if (!mOpenRouterCombo) return;
    int idx = modelId.isEmpty() ? -1 : mOpenRouterCombo->findData(modelId);
    mOpenRouterCombo->blockSignals(true);
    mOpenRouterCombo->setCurrentIndex(idx);
    if (idx < 0 && !modelId.isEmpty()) {
        mOpenRouterCombo->setEditText(modelId);
    }
    mOpenRouterCombo->blockSignals(false);
    if (triggerModelChanged) {
        if (idx >= 0) {
            onOpenRouterModelChanged(idx);
        } else if (mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked()) {
            updateParameterControlsForActiveModel(/*preserveUserTemp=*/false);
        }
    }
}

void AiAssistWidget::selectOpenRouterSlot(int slot, bool activateProvider) {
    mActiveOpenRouterSlot = (slot == 1) ? 1 : 0;
    if (mOpenRouterFastBtn) mOpenRouterFastBtn->setChecked(mActiveOpenRouterSlot == 0);
    if (mOpenRouterBetterBtn) mOpenRouterBetterBtn->setChecked(mActiveOpenRouterSlot == 1);

    const QString& targetModel = (mActiveOpenRouterSlot == 0) ? mOpenRouterFastModel : mOpenRouterBetterModel;
    applyOpenRouterModelToCombo(targetModel, true);
    if (activateProvider && mProviderOpenRouterRadio) {
        mProviderOpenRouterRadio->setChecked(true);
    }
    updateOpenRouterSlotTooltips();
}

void AiAssistWidget::saveOpenRouterDefaults() {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    QString filePath = scriptDir.filePath("openrouter_slots.json");

    QJsonObject obj;
    obj["fast_model"] = mOpenRouterFastModel;
    obj["better_model"] = mOpenRouterBetterModel;

    QJsonObject xModesObj;
    for (auto it = mXModeModelOverrides.constBegin(); it != mXModeModelOverrides.constEnd(); ++it) {
        QJsonObject mObj;
        mObj["fast_model"] = it.value().fastModel;
        mObj["better_model"] = it.value().betterModel;
        mObj["active_slot"] = it.value().activeSlot;
        xModesObj[it.key()] = mObj;
    }
    obj["x_append_modes"] = xModesObj;
    obj["active_x_preset"] = mActiveXPresetName;

    QJsonArray presetsArr;
    for (const XAppendPreset& preset : mXAppendPresets) {
        QJsonObject pObj;
        pObj["name"] = preset.name;
        pObj["description"] = preset.description;
        pObj["lean_prompt"] = preset.leanPrompt;
        pObj["use_kb"] = preset.useKb;
        QJsonObject pModesObj;
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            const XAppendPresetModeConfig cfg = preset.modes.value(mode);
            QJsonObject mcObj;
            mcObj["fast_model"] = cfg.fastModel;
            mcObj["better_model"] = cfg.betterModel;
            mcObj["active_slot"] = cfg.activeSlot;
            pModesObj[mode] = mcObj;
        }
        pObj["modes"] = pModesObj;
        presetsArr.append(pObj);
    }
    obj["x_append_presets"] = presetsArr;

    QFile f(filePath);
    if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    }
}

void AiAssistWidget::loadOpenRouterDefaults() {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    QString filePath = scriptDir.filePath("openrouter_slots.json");

    QFile f(filePath);
    if (!f.exists() || !f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        initDefaultXAppendPresets();
        applyXAppendPreset(QStringLiteral("Audacious (Lean)"), /*logChange=*/false, /*saveDefaults=*/false);
        return;
    }

    QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) {
        initDefaultXAppendPresets();
        applyXAppendPreset(QStringLiteral("Audacious (Lean)"), /*logChange=*/false, /*saveDefaults=*/false);
        return;
    }
    QJsonObject obj = doc.object();

    QString fast = obj["fast_model"].toString().trimmed();
    QString better = obj["better_model"].toString().trimmed();
    if (!fast.isEmpty()) mOpenRouterFastModel = fast;
    if (!better.isEmpty()) mOpenRouterBetterModel = better;

    const bool hasModes = obj.contains("x_append_modes") && obj["x_append_modes"].isObject();
    if (hasModes) {
        const QJsonObject xModesObj = obj["x_append_modes"].toObject();
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            if (!xModesObj.contains(mode) || !xModesObj[mode].isObject()) continue;
            const QJsonObject mObj = xModesObj[mode].toObject();
            XModeModelOverride& ov = mXModeModelOverrides[mode];
            const QString mf = mObj["fast_model"].toString().trimmed();
            const QString mb = mObj["better_model"].toString().trimmed();
            if (!mf.isEmpty()) ov.fastModel = mf;
            if (!mb.isEmpty()) ov.betterModel = mb;
            const int slot = mObj["active_slot"].toInt(-1);
            ov.activeSlot = (slot == 0 || slot == 1) ? slot : -1;
        }
    }

    mXAppendPresets.clear();
    if (obj.contains("x_append_presets") && obj["x_append_presets"].isArray()) {
        const QJsonArray arr = obj["x_append_presets"].toArray();
        for (const QJsonValue& val : arr) {
            if (!val.isObject()) continue;
            const QJsonObject pObj = val.toObject();
            const QString pName = pObj["name"].toString().trimmed();
            if (pName.isEmpty()) continue;
            XAppendPreset preset;
            preset.name = pName;
            preset.description = pObj["description"].toString().trimmed();
            preset.leanPrompt = pObj.contains("lean_prompt")
                ? pObj["lean_prompt"].toBool(true)
                : pName.contains(QStringLiteral("(Lean"), Qt::CaseInsensitive);
            preset.useKb = pObj.contains("use_kb")
                ? pObj["use_kb"].toBool(true)
                : !pName.contains(QStringLiteral("No KB"), Qt::CaseInsensitive);
            const QJsonObject pModesObj = pObj["modes"].toObject();
            for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                         QStringLiteral("design"), QStringLiteral("generate") }) {
                const QJsonObject mcObj = pModesObj[mode].toObject();
                XAppendPresetModeConfig cfg;
                const QString mf = mcObj["fast_model"].toString().trimmed();
                const QString mb = mcObj["better_model"].toString().trimmed();
                if (!mf.isEmpty()) cfg.fastModel = mf;
                if (!mb.isEmpty()) cfg.betterModel = mb;
                const int slot = mcObj["active_slot"].toInt(0);
                cfg.activeSlot = (slot == 0 || slot == 1 || slot == -1) ? slot : 0;
                preset.modes.insert(mode, cfg);
            }
            mXAppendPresets.append(preset);
        }
    }
    if (mXAppendPresets.isEmpty()) {
        initDefaultXAppendPresets();
    }

    mActiveXPresetName = obj["active_x_preset"].toString().trimmed();
    if (mActiveXPresetName.isEmpty()) {
        mActiveXPresetName = QStringLiteral("Audacious (Lean)");
    }
    if (!hasModes && !mActiveXPresetName.isEmpty()) {
        applyXAppendPreset(mActiveXPresetName, /*logChange=*/false, /*saveDefaults=*/false);
    } else if (mXLeanPromptCheck && mXUseKbCheck) {
        syncXPresetComboToCurrentModes();
    } else {
        // Checkboxes aren't created yet during early constructor boot; preserve mActiveXPresetName
        // so the X-Append tab restores its Lean/KB flags once constructed.
        refreshXPresetCombo();
    }
}

void AiAssistWidget::populateOpenRouterCombo(const QJsonArray& models) {
    mOpenRouterModels = models;

    // Work out which model should be selected after repopulating:
    // a model restored from a session takes priority, otherwise keep the active slot's model.
    QString wanted = mPendingOpenRouterModel;
    if (wanted.isEmpty()) {
        wanted = (mActiveOpenRouterSlot == 0) ? mOpenRouterFastModel : mOpenRouterBetterModel;
        if (wanted.isEmpty()) {
            wanted = comboModelId(mOpenRouterCombo);
        }
        if (wanted.isEmpty()) {
            wanted = QStringLiteral("openai/gpt-6-luna");
        }
    }

    // Do NOT silently pre-select item 0: an implicitly selected item looks
    // "chosen" in the UI while the Direct provider is still active, and picking
    // that same item would not emit currentIndexChanged.
    fillOpenRouterCombo(mOpenRouterCombo, mOpenRouterModels, wanted);

    mPendingOpenRouterModel.clear();
    // Refresh parameter controls now that OpenRouter model capabilities are loaded,
    // preserving the user's (or session's) temperature and applying any pending thinking setting.
    if (mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked()) {
        updateParameterControlsForActiveModel(/*preserveUserTemp=*/true, mPendingThinkingSetting);
        mPendingThinkingSetting.clear();
    }

    mFullStatusText = QString("OpenRouter: %1 models loaded").arg(mOpenRouterModels.size());
    mStatusBtn->setText(mFullStatusText);
}

void AiAssistWidget::fetchOpenRouterModels() {
    // Run asynchronously in its own lightweight QProcess so it never sets mCurrentProcess
    // during daemon startup and never blocks or rejects early user commands.
    QProcess* proc = new QProcess(this);
    proc->setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList args;
    args << backendScriptPath() << "list_openrouter_models" << "{}";
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this, proc](int exitCode, QProcess::ExitStatus exitStatus) {
        if (exitStatus == QProcess::NormalExit && exitCode == 0) {
            QJsonDocument doc = QJsonDocument::fromJson(proc->readAllStandardOutput());
            if (!doc.isNull() && doc.isObject()) {
                QJsonObject result = doc.object();
                if (result.contains("error") && !result["error"].toString().isEmpty()) {
                    if (!mDaemonBusy) {
                        mFullStatusText = "OpenRouter: " + result["error"].toString();
                        mStatusBtn->setText(mFullStatusText.left(30) + (mFullStatusText.length() > 30 ? "..." : ""));
                    }
                } else {
                    populateOpenRouterCombo(result["models"].toArray());
                }
            }
        }
        proc->deleteLater();
    });
    proc->start(pythonPath(), args);
}

void AiAssistWidget::onOpenRouterBrowseClicked() {
    auto openDialog = [this]() {
        if (mOpenRouterModels.isEmpty()) {
            QMessageBox::warning(this, tr("No Models"), tr("No OpenRouter models found. Please ensure your API key is set."));
            return;
        }
        OpenRouterBrowserDialog dlg(mOpenRouterModels, this);
        if (dlg.exec() == QDialog::Accepted) {
            QString id = dlg.selectedModelId();
            if (!id.isEmpty()) {
                if (mActiveOpenRouterSlot == 0) mOpenRouterFastModel = id;
                else mOpenRouterBetterModel = id;
                applyOpenRouterModelToCombo(id, true);
                mProviderOpenRouterRadio->setChecked(true);
                updateOpenRouterSlotTooltips();
            }
        }
    };

    if (mOpenRouterModels.isEmpty()) {
        mFullStatusText = "Fetching OpenRouter models...";
        mStatusBtn->setText(mFullStatusText);
        runBackendCommand("list_openrouter_models", QJsonObject(), [this, openDialog](const QJsonObject& result) {
            if (result.contains("error") && !result["error"].toString().isEmpty()) {
                mFullStatusText = "OpenRouter: " + result["error"].toString();
                mStatusBtn->setText(mFullStatusText.left(30) + (mFullStatusText.length() > 30 ? "..." : ""));
                return;
            }
            populateOpenRouterCombo(result["models"].toArray());
            openDialog();
        });
    } else {
        openDialog();
    }
}

void AiAssistWidget::onOpenRouterDefaultsClicked() {
    auto openDialog = [this]() {
        OpenRouterDefaultsDialog dlg(mOpenRouterModels, mOpenRouterFastModel, mOpenRouterBetterModel, this);
        if (dlg.exec() == QDialog::Accepted) {
            QString newFast = dlg.fastModelId();
            QString newBetter = dlg.betterModelId();
            if (!newFast.isEmpty()) mOpenRouterFastModel = newFast;
            if (!newBetter.isEmpty()) mOpenRouterBetterModel = newBetter;
            saveOpenRouterDefaults();
            updateOpenRouterSlotTooltips();

            const QString& activeModel = (mActiveOpenRouterSlot == 0) ? mOpenRouterFastModel : mOpenRouterBetterModel;
            applyOpenRouterModelToCombo(activeModel, mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked());

            mFullStatusText = tr("Saved OpenRouter defaults (Fast: %1, Better: %2)")
                                  .arg(mOpenRouterFastModel, mOpenRouterBetterModel);
            mStatusBtn->setText(mFullStatusText.left(45) + (mFullStatusText.length() > 45 ? "..." : ""));
        }
    };

    if (mOpenRouterModels.isEmpty()) {
        mFullStatusText = "Fetching OpenRouter models...";
        mStatusBtn->setText(mFullStatusText);
        runBackendCommand("list_openrouter_models", QJsonObject(), [this, openDialog](const QJsonObject& result) {
            if (result.contains("error") && !result["error"].toString().isEmpty()) {
                mFullStatusText = "OpenRouter: " + result["error"].toString();
                mStatusBtn->setText(mFullStatusText.left(30) + (mFullStatusText.length() > 30 ? "..." : ""));
            } else {
                populateOpenRouterCombo(result["models"].toArray());
            }
            openDialog();
        });
    } else {
        openDialog();
    }
}

static QString effortDisplayLabel(const QString& effort, bool isDefault) {
    QString label;
    if (effort == "none") label = QObject::tr("Off");
    else if (effort == "minimal") label = QObject::tr("Min");
    else if (effort == "low") label = QObject::tr("Low");
    else if (effort == "medium") label = QObject::tr("Med");
    else if (effort == "high") label = QObject::tr("High");
    else if (effort == "xhigh") label = QObject::tr("XHigh");
    else if (effort == "max") label = QObject::tr("Max");
    else label = effort;
    return isDefault ? (label + QStringLiteral("*")) : label;
}

QJsonObject AiAssistWidget::activeModelCapabilities() const {
    if (mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked()) {
        QString modelId = comboModelId(mOpenRouterCombo);
        for (const QJsonValue& v : mOpenRouterModels) {
            QJsonObject m = v.toObject();
            if (m["id"].toString() == modelId) {
                m["_source"] = QStringLiteral("openrouter");
                m["_known"] = true;
                return m;
            }
        }
        // Unknown or not-yet-fetched OpenRouter model
        QJsonObject unknown;
        unknown["id"] = modelId;
        unknown["_source"] = QStringLiteral("openrouter");
        unknown["_known"] = false;
        unknown["supports_temperature"] = true;
        unknown["min_temp"] = 0.0;
        unknown["max_temp"] = 2.0;
        unknown["default_temp"] = 0.7;
        unknown["reasoning_mode"] = QStringLiteral("unknown");
        return unknown;
    }

    QString directModel = mModelCombo ? mModelCombo->currentText() : QString();
    QJsonObject conf = mModelConfig.value(directModel);
    if (conf.isEmpty()) {
        // Fallback defaults if list_models failed
        conf["supports_temperature"] = true;
        conf["min_temp"] = 0.0;
        conf["max_temp"] = directModel.startsWith("anthropic/") ? 1.0 : 2.0;
        conf["default_temp"] = directModel.startsWith("anthropic/") ? 0.5 : 0.7;
        if (directModel.startsWith("gemini/") || directModel.startsWith("anthropic/")) {
            conf["reasoning_mode"] = QStringLiteral("budget");
        } else {
            conf["reasoning_mode"] = QStringLiteral("none");
        }
        if (directModel.startsWith("anthropic/")) {
            conf["thinking_forces_temp"] = 1.0;
        }
    }
    conf["id"] = directModel;
    conf["_source"] = QStringLiteral("direct");
    conf["_known"] = true;
    return conf;
}

void AiAssistWidget::updateParameterControlsForActiveModel(bool preserveUserTemp,
                                                           const QString& preferredThinking) {
    if (!mTempSlider || !mTempLabel || !mThinkingCombo) return;

    const QJsonObject caps = activeModelCapabilities();
    const bool isOR = (caps["_source"].toString() == QStringLiteral("openrouter"));
    const bool isKnown = caps["_known"].toBool(true);
    const QString modelId = caps["id"].toString();
    const bool supportsTemp = caps.value("supports_temperature").toBool(true);
    const double minTemp = caps.value("min_temp").toDouble(0.0);
    const double maxTemp = caps.value("max_temp").toDouble(2.0);
    const double defaultTemp = caps.value("default_temp").toDouble(0.7);
    const QString rMode = caps.value("reasoning_mode").toString(QStringLiteral("none"));
    const bool mandatory = caps.value("reasoning_mandatory").toBool(false);

    // 1. Update Thinking / Reasoning combo
    QString targetThinking = preferredThinking;
    if (targetThinking.isEmpty()) {
        targetThinking = mThinkingCombo->currentData().toString();
    }

    mThinkingCombo->blockSignals(true);
    mThinkingCombo->clear();

    QString defaultData;
    if (rMode == QStringLiteral("effort")) {
        if (mThinkingTitleLabel) mThinkingTitleLabel->setText(tr("Effort:"));
        const QJsonArray efforts = caps["supported_efforts"].toArray();
        const QString defEff = caps["default_effort"].toString();
        for (const QJsonValue& ev : efforts) {
            const QString eff = ev.toString();
            if (eff.isEmpty()) continue;
            const bool isDef = (!defEff.isEmpty() && eff == defEff);
            mThinkingCombo->addItem(effortDisplayLabel(eff, isDef), QStringLiteral("effort:") + eff);
            if (isDef) defaultData = QStringLiteral("effort:") + eff;
        }
        if (defaultData.isEmpty() && mThinkingCombo->count() > 0) {
            defaultData = mThinkingCombo->itemData(0).toString();
        }
        mThinkingCombo->setEnabled(mThinkingCombo->count() > 0);
        mThinkingCombo->setToolTip(
            tr("OpenRouter reasoning effort for %1 (* = model default).%2")
                .arg(modelId, mandatory ? tr("\nReasoning is mandatory for this model.") : QString()));
    } else if (rMode == QStringLiteral("budget")) {
        if (mThinkingTitleLabel) mThinkingTitleLabel->setText(tr("Think:"));
        if (!mandatory) {
            mThinkingCombo->addItem(tr("Off"), QStringLiteral("budget:0"));
        }
        mThinkingCombo->addItem(tr("1k"), QStringLiteral("budget:1024"));
        mThinkingCombo->addItem(tr("4k"), QStringLiteral("budget:4096"));
        mThinkingCombo->addItem(tr("8k"), QStringLiteral("budget:8192"));
        mThinkingCombo->addItem(tr("16k"), QStringLiteral("budget:16384"));
        defaultData = mandatory ? QStringLiteral("budget:4096") : QStringLiteral("budget:0");
        mThinkingCombo->setEnabled(true);
        mThinkingCombo->setToolTip(
            tr("Thinking token budget for %1.").arg(modelId));
    } else if (rMode == QStringLiteral("toggle")) {
        if (mThinkingTitleLabel) mThinkingTitleLabel->setText(tr("Think:"));
        const bool defOn = caps.value("default_enabled").toBool(true);
        mThinkingCombo->addItem(tr("Off"), QStringLiteral("enabled:false"));
        mThinkingCombo->addItem(tr("On"), QStringLiteral("enabled:true"));
        defaultData = defOn ? QStringLiteral("enabled:true") : QStringLiteral("enabled:false");
        mThinkingCombo->setEnabled(true);
        mThinkingCombo->setToolTip(
            tr("Enable or disable reasoning for %1.").arg(modelId));
    } else if (rMode == QStringLiteral("mandatory")) {
        if (mThinkingTitleLabel) mThinkingTitleLabel->setText(tr("Think:"));
        mThinkingCombo->addItem(tr("Always On"), QStringLiteral("auto"));
        defaultData = QStringLiteral("auto");
        mThinkingCombo->setEnabled(false);
        mThinkingCombo->setToolTip(
            tr("Reasoning is always enabled and fixed by %1 (cannot be turned off or tuned).").arg(modelId));
    } else if (rMode == QStringLiteral("unknown")) {
        if (mThinkingTitleLabel) mThinkingTitleLabel->setText(tr("Effort:"));
        mThinkingCombo->addItem(tr("Auto"), QStringLiteral("auto"));
        mThinkingCombo->addItem(tr("Off"), QStringLiteral("effort:none"));
        mThinkingCombo->addItem(tr("Low"), QStringLiteral("effort:low"));
        mThinkingCombo->addItem(tr("Med"), QStringLiteral("effort:medium"));
        mThinkingCombo->addItem(tr("High"), QStringLiteral("effort:high"));
        mThinkingCombo->addItem(tr("XHigh"), QStringLiteral("effort:xhigh"));
        mThinkingCombo->addItem(tr("Max"), QStringLiteral("effort:max"));
        defaultData = QStringLiteral("auto");
        mThinkingCombo->setEnabled(true);
        mThinkingCombo->setToolTip(
            tr("OpenRouter model metadata not loaded yet (or custom model ID).\nAuto uses the model's native default."));
    } else {
        // "none"
        if (mThinkingTitleLabel) mThinkingTitleLabel->setText(tr("Think:"));
        mThinkingCombo->addItem(tr("N/A"), QStringLiteral("none"));
        defaultData = QStringLiteral("none");
        mThinkingCombo->setEnabled(false);
        mThinkingCombo->setToolTip(
            tr("%1 does not support extended reasoning / thinking.").arg(modelId));
    }

    int selIdx = !targetThinking.isEmpty() ? mThinkingCombo->findData(targetThinking) : -1;
    if (selIdx < 0 && !defaultData.isEmpty()) {
        selIdx = mThinkingCombo->findData(defaultData);
    }
    if (selIdx >= 0) {
        mThinkingCombo->setCurrentIndex(selIdx);
    }
    mThinkingCombo->blockSignals(false);

    // 2. Update Temperature slider
    const bool hasForcedTemp = caps.contains("thinking_forces_temp");
    const QString curThink = mThinkingCombo->currentData().toString();
    const bool anthropicThinkingActive = hasForcedTemp && curThink.startsWith("budget:") && curThink != "budget:0";

    mTempSlider->blockSignals(true);
    if (!supportsTemp) {
        mTempSlider->setEnabled(false);
        mTempLabel->setText(tr("N/A"));
        mTempLabel->setStyleSheet("color: #777; font-size: 11px;");
        QString tip = tr("Temperature is not supported by %1 (controlled internally by the model).").arg(modelId);
        mTempSlider->setToolTip(tip);
        mTempLabel->setToolTip(tip);
    } else if (anthropicThinkingActive) {
        const double forced = caps.value("thinking_forces_temp").toDouble(1.0);
        mTempSlider->setRange(qRound(minTemp * 10), qRound(maxTemp * 10));
        mTempSlider->setValue(qRound(forced * 10));
        mTempSlider->setEnabled(false);
        mTempLabel->setText(QString::number(forced, 'f', 1));
        mTempLabel->setStyleSheet("color: #999; font-size: 11px;");
        QString tip = tr("Locked to %1 while native thinking is enabled for %2.").arg(QString::number(forced, 'f', 1), modelId);
        mTempSlider->setToolTip(tip);
        mTempLabel->setToolTip(tip);
    } else {
        const int minVal = qRound(minTemp * 10);
        const int maxVal = qRound(maxTemp * 10);
        const int prevVal = mTempSlider->value();
        mTempSlider->setRange(minVal, maxVal);
        const int targetVal = preserveUserTemp
            ? qBound(minVal, prevVal, maxVal)
            : qBound(minVal, qRound(defaultTemp * 10), maxVal);
        mTempSlider->setValue(targetVal);
        mTempSlider->setEnabled(true);
        mTempLabel->setText(QString::number(targetVal / 10.0, 'f', 1));
        mTempLabel->setStyleSheet("font-size: 11px;");
        QString tip = tr("Sampling temperature for %1 (%2 - %3, default %4).")
                          .arg(modelId)
                          .arg(minTemp, 0, 'f', 1)
                          .arg(maxTemp, 0, 'f', 1)
                          .arg(defaultTemp, 0, 'f', 1);
        mTempSlider->setToolTip(tip);
        mTempLabel->setToolTip(tip);
    }
    mTempSlider->blockSignals(false);

    // 3. Update compact capability badge on Row 1c
    if (mParamInfoLabel) {
        QStringList parts;
        parts << (isOR ? tr("OR") : tr("Direct"));
        if (!isKnown) {
            parts << tr("loading...");
        } else {
            if (!supportsTemp) parts << tr("no temp");
            if (rMode == QStringLiteral("effort")) parts << tr("effort");
            else if (rMode == QStringLiteral("budget")) parts << tr("budget");
            else if (rMode == QStringLiteral("toggle")) parts << tr("toggle");
            else if (rMode == QStringLiteral("mandatory")) parts << tr("always-on");
            else parts << tr("no think");
        }
        mParamInfoLabel->setText(parts.join(QStringLiteral(" \u00B7 ")));
        mParamInfoLabel->setToolTip(tr("Active model: %1").arg(modelId));
    }
}

void AiAssistWidget::onThinkingComboChanged(int /*index*/) {
    // Re-evaluate temperature lock (e.g. Direct Anthropic Claude 3.7 forces temp=1.0 when thinking > 0)
    const QJsonObject caps = activeModelCapabilities();
    if (caps.contains("thinking_forces_temp")) {
        updateParameterControlsForActiveModel(/*preserveUserTemp=*/true, mThinkingCombo->currentData().toString());
    }
}

void AiAssistWidget::onOpenRouterModelChanged(int index) {
    if (index < 0) return;
    if (mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked()) {
        updateParameterControlsForActiveModel(/*preserveUserTemp=*/false);
    }
}

void AiAssistWidget::onModelChanged(const QString& /*modelName*/) {
    if (mProviderDirectRadio && mProviderDirectRadio->isChecked()) {
        updateParameterControlsForActiveModel(/*preserveUserTemp=*/false);
    }
}

void AiAssistWidget::onTemperatureSliderChanged(int value) {
    double temp = value / 10.0;
    mTempLabel->setText(QString::number(temp, 'f', 1));
}

// --- Session Persistence ---

void AiAssistWidget::connectDocumentSignals() {
    DocumentManager* dm = Main::instance()->documentManager();
    connect(dm, &DocumentManager::saved, this, &AiAssistWidget::onDocumentSaved);
    connect(dm, &DocumentManager::showRequest, this, &AiAssistWidget::onDocumentShown);
    connect(dm, &DocumentManager::opened, this, &AiAssistWidget::onDocumentShown);
    connect(dm, &DocumentManager::closed, this, &AiAssistWidget::onDocumentClosed);

    if (ScProcess* sc = Main::scProcess()) {
        connect(sc, &ScProcess::response, this, [this](const QString& selector, const QString& data) {
            if (selector == QStringLiteral("designMidiSources")) {
                populateDesignMidiCombos(data);
            } else if (selector == QStringLiteral("designMidiBound")) {
                try {
                    const YAML::Node root = YAML::Load(data.toStdString());
                    if (root && root.IsSequence() && root.size() >= 4) {
                        const QString mode = QString::fromStdString(root[0].as<std::string>());
                        const QString dev = QString::fromStdString(root[1].as<std::string>());
                        const QString uid = QString::fromStdString(root[2].as<std::string>());
                        const int rebound = root[3].as<int>();
                        static QString sLastMidiBoundSig;
                        const QString midiSig = QStringLiteral("%1|%2|%3|%4").arg(mode, dev, uid).arg(rebound);
                        if (rebound == 0 && midiSig == sLastMidiBoundSig) {
                            return;
                        }
                        sLastMidiBoundSig = midiSig;
                        if (mXAutoAppendLog) {
                            mXAutoAppendLog->append(
                                QString("<span style='color:#d35400;'>[DESIGN MIDI BOUND]</span> %1 (mode=%2, uid=%3, %4 MIDIdef(s))")
                                    .arg(dev.toHtmlEscaped(), mode.toHtmlEscaped(), uid.toHtmlEscaped())
                                    .arg(rebound));
                        }
                        QJsonObject obj;
                        obj["mode"] = mode;
                        obj["device"] = dev;
                        obj["uid"] = uid;
                        obj["rebound_mididefs"] = rebound;
                        logPerformanceTraceEvent(
                            QStringLiteral("design_midi_bound"),
                            obj,
                            QString("Design MIDI bound: `%1` (mode=%2, uid=%3, %4 MIDIdefs)").arg(dev, mode, uid).arg(rebound),
                            true);
                    }
                } catch (...) {
                }
            } else if (selector == QStringLiteral("classLibraryRecompiled")) {
                QTimer::singleShot(450, this, [this]() {
                    refreshDesignMidiControllers();
                    if (mXDesignMidiCombo) {
                        applySelectedDesignMidiToLang(mXDesignMidiCombo->currentData().toString());
                    }
                });
            }
        });
        QTimer::singleShot(800, this, &AiAssistWidget::refreshDesignMidiControllers);
    }

    // Catch-up: the initial document may have been shown before we connected,
    // so restore its session now if one exists on disk.
    Document* current = dm->activeDocument();
    if (current) {
        onDocumentShown(current, -1, 0);
    }

    // Clear any stale .pending_rag_blocks.json / .pending_dirty_rag_blocks.json left behind by an abnormal exit
    QString staleRagPath = QFileInfo(backendScriptPath()).absolutePath() + "/use-logs/.pending_rag_blocks.json";
    if (QFile::exists(staleRagPath)) {
        QFile::remove(staleRagPath);
    }
    QString staleDirtyRagPath = QFileInfo(backendScriptPath()).absolutePath() + "/use-logs/.pending_dirty_rag_blocks.json";
    if (QFile::exists(staleDirtyRagPath)) {
        QFile::remove(staleDirtyRagPath);
    }

    // Init the session log with the real active file (deferred from constructor)
    QProcess initProc;
    initProc.setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList initArgs;
    QJsonObject initData = basePayload();
    initArgs << backendScriptPath() << "init_session" << QJsonDocument(initData).toJson(QJsonDocument::Compact);
    initProc.start(pythonPath(), initArgs);
    initProc.waitForFinished(3000);

    // Initial fetch of session stats
    tryUpdateSessionStats();
    fetchOpenRouterModels();

    // Fire-and-forget: sync pending session logs to Google Docs.
    // Heap-allocated so the process survives past this function's scope.
    // If Google OAuth re-auth is needed, the browser flow has unlimited time.
    QProcess* syncProc = new QProcess(this);
    syncProc->setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList syncArgs;
    syncArgs << backendScriptPath() << "sync_to_drive" << QJsonDocument(QJsonObject()).toJson(QJsonDocument::Compact);
    connect(syncProc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            syncProc, &QProcess::deleteLater);
    syncProc->start(pythonPath(), syncArgs);
}

QString AiAssistWidget::sessionFilePath(Document* doc) const {
    if (!doc) return QString();
    QString path = doc->filePath();
    if (path.isEmpty()) {
        QString uuidStr = QString::fromLatin1(doc->id());
        QString scriptDir = QFileInfo(backendScriptPath()).absolutePath();
        return scriptDir + "/use-logs/.untitled_" + uuidStr + ".ai-session.json";
    }
    return path + ".ai-session.json";
}

bool AiAssistWidget::hasSessionContent() const {
    return !mGenPrompt->toPlainText().trimmed().isEmpty()
        || !mGenPlanOutput->toPlainText().trimmed().isEmpty()
        || !mDesignPrompt->toPlainText().trimmed().isEmpty()
        || !mDesignPlanOutput->toPlainText().trimmed().isEmpty()
        || !mComposePrompt->toPlainText().trimmed().isEmpty()
        || !mComposePlanOutput->toPlainText().trimmed().isEmpty()
        || !mCustomPrompt->toPlainText().trimmed().isEmpty()
        || !mCompositionState.isEmpty()
        || !mLearnChatHistory.isEmpty()
        || !mAppendPrompt->toPlainText().trimmed().isEmpty()
        || !mXPrompt->toPlainText().trimmed().isEmpty()
        || !mLearnHistory->toPlainText().trimmed().isEmpty();
}

bool AiAssistWidget::hasApiKeyForModel(const QString& modelKey) {
    QString provider;
    if (modelKey.startsWith(QStringLiteral("openrouter:"), Qt::CaseInsensitive)
        || modelKey.startsWith(QStringLiteral("openrouter/"), Qt::CaseInsensitive)) {
        provider = QStringLiteral("openrouter");
    } else {
        if (mModelConfig.contains(modelKey)) {
            provider = mModelConfig[modelKey]["provider"].toString();
        }
        if (provider.isEmpty() && modelKey.contains('/')) {
            provider = modelKey.section('/', 0, 0).toLower();
        }
    }

    if (provider.isEmpty()) return true; // Can't validate, assume ok
    provider = provider.toLower().trimmed();
    if (provider == "ollama") return true; // Local Ollama needs no API key

    QStringList candidateKeys;
    if (provider == "gemini") {
        candidateKeys << "GEMINI_API_KEY" << "GOOGLE_API_KEY";
    } else if (provider == "openrouter") {
        candidateKeys << "OPENROUTER_API_KEY";
    } else if (provider == "anthropic") {
        candidateKeys << "ANTHROPIC_API_KEY";
    } else if (provider == "openai") {
        candidateKeys << "OPENAI_API_KEY";
    } else if (provider == "deepseek") {
        candidateKeys << "DEEPSEEK_API_KEY";
    } else {
        candidateKeys << provider.toUpper() + "_API_KEY";
    }

    // 1. Check system and process environment variables first
    for (const QString& key : candidateKeys) {
        QString envVal = QString::fromLocal8Bit(qgetenv(key.toUtf8().constData())).trimmed();
        if (!envVal.isEmpty()) return true;
        envVal = QProcessEnvironment::systemEnvironment().value(key).trimmed();
        if (!envVal.isEmpty()) return true;
    }

    // 2. Check .env file(s) - both sc-gen-rag/.env and root workspace .env
    QStringList envPaths;
    QString backendScript = backendScriptPath();
    envPaths << QFileInfo(backendScript).absolutePath() + QDir::separator() + ".env";
    QDir parentDir = QFileInfo(backendScript).dir();
    parentDir.cdUp();
    envPaths << parentDir.filePath(".env");

    for (const QString& envPath : envPaths) {
        QFile file(envPath);
        if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
            QTextStream in(&file);
            while (!in.atEnd()) {
                QString line = in.readLine().trimmed();
                if (line.startsWith(QChar(0xFEFF)))
                    line = line.mid(1).trimmed();
                if (line.isEmpty() || line.startsWith('#'))
                    continue;
                if (line.startsWith("export ", Qt::CaseInsensitive))
                    line = line.mid(7).trimmed();

                int eqIdx = line.indexOf('=');
                if (eqIdx == -1) continue;

                QString k = line.left(eqIdx).trimmed();
                QString v = line.mid(eqIdx + 1).trimmed();
                if ((v.startsWith('"') && v.endsWith('"') && v.length() >= 2) ||
                    (v.startsWith(QChar('\'')) && v.endsWith(QChar('\'')) && v.length() >= 2)) {
                    v = v.mid(1, v.length() - 2).trimmed();
                }

                for (const QString& targetKey : candidateKeys) {
                    if (k.compare(targetKey, Qt::CaseInsensitive) == 0 && !v.isEmpty()) {
                        return true;
                    }
                }
            }
        }
    }
    return false;
}

bool AiAssistWidget::hasApiKeyForCurrentModel() {
    if (mProviderOpenRouterRadio && mProviderOpenRouterRadio->isChecked()) {
        return hasApiKeyForModel(QStringLiteral("openrouter:"));
    }
    return hasApiKeyForModel(currentModelKey());
}

void AiAssistWidget::saveSessionFor(Document* doc) {
    if (!doc) return;
    
    QJsonObject session;
    session["gen_prompt"] = mGenPrompt->toPlainText();
    session["gen_plan"] = mGenPlanOutput->toPlainText();
    session["gen_use_kb"] = mGenUseKb->isChecked();
    session["gen_include_ending"] = mGenIncludeEnding->isChecked();
    session["design_prompt"] = mDesignPrompt->toPlainText();
    session["design_plan"] = mDesignPlanOutput->toPlainText();
    session["design_use_kb"] = mDesignUseKb->isChecked();
    session["append_prompt"] = mAppendPrompt->toPlainText();
    session["append_use_kb"] = mAppendUseKb->isChecked();
    session["append_log"] = mAutoAppendLog->toHtml();
    session["append_block_index"] = mDictationBlockIndex;
    
    session["x_append_prompt"] = mXPrompt->toPlainText();
    session["x_append_use_kb"] = mXUseKbCheck->isChecked();
    session["x_append_lean_prompt"] = mXLeanPromptCheck ? mXLeanPromptCheck->isChecked() : false;
    session["x_append_auto_switch"] = mXAutoSwitchCheck ? mXAutoSwitchCheck->isChecked() : false;
    session["x_append_auto_fix"] = mXAutoFixCheck ? mXAutoFixCheck->isChecked() : false;
    session["x_append_auto_fix_attempts"] = mXAutoFixAttemptsCombo ? mXAutoFixAttemptsCombo->currentData().toInt() : 1;
    session["x_append_multitrack_rec"] = mXMultitrackRecCheck ? mXMultitrackRecCheck->isChecked() : true;
    session["x_append_log"] = mXAutoAppendLog->toHtml();
    session["x_append_block_index"] = mXDictationBlockIndex;
    session["x_append_mode"] = currentXAppendMode();

    QJsonObject xModeModelsObj;
    for (auto it = mXModeModelOverrides.constBegin(); it != mXModeModelOverrides.constEnd(); ++it) {
        QJsonObject mObj;
        mObj["fast_model"] = it.value().fastModel;
        mObj["better_model"] = it.value().betterModel;
        mObj["active_slot"] = it.value().activeSlot;
        xModeModelsObj[it.key()] = mObj;
    }
    session["x_append_mode_models"] = xModeModelsObj;
    session["x_append_active_preset"] = mActiveXPresetName;
    session["composition_state"] = mCompositionState;
    session["learn_history"] = mLearnHistory->toPlainText();
    session["learn_chat_history"] = mLearnChatHistory;
    session["model"] = currentModelKey();
    session["openrouter_fast_model"] = mOpenRouterFastModel;
    session["openrouter_better_model"] = mOpenRouterBetterModel;
    session["openrouter_active_slot"] = mActiveOpenRouterSlot;
    session["temperature"] = mTempSlider->value();
    if (mThinkingCombo) {
        session["thinking_setting"] = mThinkingCombo->currentData().toString();
    }
    session["remake_prompt"] = mRemakePrompt->toPlainText();
    session["kb_description"] = mKbDescription->toPlainText();
    session["compose_prompt"] = mComposePrompt->toPlainText();
    session["compose_plan"] = mComposePlanOutput->toPlainText();
    session["compose_use_kb"] = mComposeUseKb->isChecked();

    session["custom_prompt"] = mCustomPrompt->toPlainText();
    session["custom_use_kb"] = mCustomUseKb->isChecked();
    session["custom_sys_msgs"] = QJsonArray::fromStringList(mCustomSelectedSysMsgs);
    session["gen_plan_sys_msgs"] = QJsonArray::fromStringList(mGenPlanSysMsgs);
    session["gen_code_sys_msgs"] = QJsonArray::fromStringList(mGenCodeSysMsgs);
    session["design_plan_sys_msgs"] = QJsonArray::fromStringList(mDesignPlanSysMsgs);
    session["design_code_sys_msgs"] = QJsonArray::fromStringList(mDesignCodeSysMsgs);
    session["compose_plan_sys_msgs"] = QJsonArray::fromStringList(mComposePlanSysMsgs);
    session["compose_code_sys_msgs"] = QJsonArray::fromStringList(mComposeCodeSysMsgs);
    session["append_sys_msgs"] = QJsonArray::fromStringList(mAppendSysMsgs);
    session["fix_sys_msgs"] = QJsonArray::fromStringList(mFixSysMsgs);
    session["remake_sys_msgs"] = QJsonArray::fromStringList(mRemakeSysMsgs);
    session["learn_sys_msgs"] = QJsonArray::fromStringList(mLearnSysMsgs);

    if (PromptNavBar* navBar = promptNavBar()) {
        session["prompt_blocks"] = navBar->serializeForDocument(doc);
    }

    // Enrich with Stats Labels state
    session["stats_cost_text"] = mSessionStatsBtn->text();
    session["stats_eco_text"] = mEcoLabel->text();
    session["stats_wait_text"] = mTotalWaitLabel->text();
    session["stats_ctx_text"] = mContextLabel->text();
    session["stats_ctx_value"] = mContextBar->value();

    QString savePath = sessionFilePath(doc);
    // Write session sidecar immediately so UI state is guaranteed to be persisted even on fast IDE shutdown
    {
        QFile f(savePath);
        if (f.open(QIODevice::WriteOnly)) {
            f.write(QJsonDocument(session).toJson());
        }
    }

    // Fetch and embed the raw markdown log asynchronously for perfect re-import
    QProcess* proc = new QProcess(this);
    proc->setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList args;
    QJsonObject data = basePayload();
    data["active_file"] = doc->filePath();
    args << backendScriptPath() << "get_raw_session_log" << QJsonDocument(data).toJson(QJsonDocument::Compact);

    // Pass session data to lambda to enrich with raw_log when process finishes
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [proc, session, savePath]() mutable {
        QJsonDocument jsonDoc = QJsonDocument::fromJson(proc->readAllStandardOutput());
        if (!jsonDoc.isNull() && jsonDoc.isObject()) {
            session["raw_log"] = jsonDoc.object()["raw_log"].toString();
        }

        QFile f(savePath);
        if (f.open(QIODevice::WriteOnly)) {
            f.write(QJsonDocument(session).toJson());
        }
        proc->deleteLater();
    });

    proc->start(pythonPath(), args);
}

void AiAssistWidget::restoreSessionFor(const QString& filePath, bool forceNavRestore) {
    if (filePath.isEmpty()) return;
    
    QFile f(filePath);
    if (!f.open(QIODevice::ReadOnly)) return;
    
    QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (doc.isNull() || !doc.isObject()) return;
    
    QJsonObject session = doc.object();
    
    mGenPrompt->setPlainText(session["gen_prompt"].toString());
    mGenPlanOutput->setPlainText(session["gen_plan"].toString());
    mGenUseKb->setChecked(session["gen_use_kb"].toBool());
    mGenIncludeEnding->setChecked(session["gen_include_ending"].toBool(true));
    mDesignPrompt->setPlainText(session["design_prompt"].toString());
    mDesignPlanOutput->setPlainText(session["design_plan"].toString());
    mDesignUseKb->setChecked(session["design_use_kb"].toBool(true));
    mAppendPrompt->setPlainText(session["append_prompt"].toString());
    if (session.contains("append_use_kb")) mAppendUseKb->setChecked(session["append_use_kb"].toBool(true));
    if (session.contains("append_log")) mAutoAppendLog->setHtml(session["append_log"].toString());
    if (session.contains("append_block_index")) mDictationBlockIndex = session["append_block_index"].toInt();

    mXPrompt->setPlainText(session["x_append_prompt"].toString());
    if (session.contains("x_append_use_kb")) mXUseKbCheck->setChecked(session["x_append_use_kb"].toBool(true));
    if (mXLeanPromptCheck && session.contains("x_append_lean_prompt")) mXLeanPromptCheck->setChecked(session["x_append_lean_prompt"].toBool(false));
    if (mXAutoSwitchCheck && session.contains("x_append_auto_switch")) mXAutoSwitchCheck->setChecked(session["x_append_auto_switch"].toBool(false));
    if (mXAutoFixCheck && session.contains("x_append_auto_fix")) mXAutoFixCheck->setChecked(session["x_append_auto_fix"].toBool(false));
    if (mXAutoFixAttemptsCombo && session.contains("x_append_auto_fix_attempts")) {
        int att = qBound(1, session["x_append_auto_fix_attempts"].toInt(1), 5);
        int idx = mXAutoFixAttemptsCombo->findData(att);
        if (idx >= 0) mXAutoFixAttemptsCombo->setCurrentIndex(idx);
    }
    if (mXMultitrackRecCheck && session.contains("x_append_multitrack_rec"))
        mXMultitrackRecCheck->setChecked(session["x_append_multitrack_rec"].toBool(true));
    if (session.contains("x_append_log")) mXAutoAppendLog->setHtml(session["x_append_log"].toString());
    if (session.contains("x_append_block_index")) mXDictationBlockIndex = session["x_append_block_index"].toInt();
    if (session.contains("x_append_mode")) {
        QString xMode = session["x_append_mode"].toString();
        if (xMode == "compose") mXComposeRadio->setChecked(true);
        else if (xMode == "design") mXDesignRadio->setChecked(true);
        else if (xMode == "generate") mXGenerateRadio->setChecked(true);
        else mXAppendRadio->setChecked(true);
    }
    if (session.contains("x_append_mode_models") && session["x_append_mode_models"].isObject()) {
        const QJsonObject xModeModelsObj = session["x_append_mode_models"].toObject();
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            if (!xModeModelsObj.contains(mode) || !xModeModelsObj[mode].isObject()) continue;
            const QJsonObject mObj = xModeModelsObj[mode].toObject();
            XModeModelOverride& ov = mXModeModelOverrides[mode];
            const QString mf = mObj["fast_model"].toString().trimmed();
            const QString mb = mObj["better_model"].toString().trimmed();
            if (!mf.isEmpty()) ov.fastModel = mf;
            if (!mb.isEmpty()) ov.betterModel = mb;
            const int slot = mObj["active_slot"].toInt(-1);
            ov.activeSlot = (slot == 0 || slot == 1) ? slot : -1;
        }
        updateAllXModeModelUi();
        if (session.contains("x_append_active_preset")) {
            mActiveXPresetName = session["x_append_active_preset"].toString().trimmed();
        }
        syncXPresetComboToCurrentModes();
    }
    mCompositionState = session["composition_state"].toString();
    mLearnHistory->setPlainText(session["learn_history"].toString());
    mLearnChatHistory = session["learn_chat_history"].toString();
    mRemakePrompt->setPlainText(session["remake_prompt"].toString());
    mKbDescription->setPlainText(session["kb_description"].toString());
    mComposePrompt->setPlainText(session["compose_prompt"].toString());
    mComposePlanOutput->setPlainText(session["compose_plan"].toString());
    if (session.contains("compose_use_kb")) mComposeUseKb->setChecked(session["compose_use_kb"].toBool(true));

    mCustomPrompt->setPlainText(session["custom_prompt"].toString());
    if (session.contains("custom_use_kb")) mCustomUseKb->setChecked(session["custom_use_kb"].toBool(true));
    if (session.contains("custom_sys_msgs")) {
        QJsonArray msgs = session["custom_sys_msgs"].toArray();
        mCustomSelectedSysMsgs.clear();
        for (int i = 0; i < msgs.size(); ++i) {
            mCustomSelectedSysMsgs.append(msgs[i].toString());
        }
    }

    // Helper to restore a QStringList from a JSON array key
    auto restoreSysMsgs = [&](const QString& key, QStringList& target) {
        if (session.contains(key)) {
            QJsonArray arr = session[key].toArray();
            target.clear();
            for (int i = 0; i < arr.size(); ++i) target.append(arr[i].toString());
        }
    };
    restoreSysMsgs("gen_plan_sys_msgs", mGenPlanSysMsgs);
    restoreSysMsgs("gen_code_sys_msgs", mGenCodeSysMsgs);
    restoreSysMsgs("design_plan_sys_msgs", mDesignPlanSysMsgs);
    restoreSysMsgs("design_code_sys_msgs", mDesignCodeSysMsgs);
    restoreSysMsgs("compose_plan_sys_msgs", mComposePlanSysMsgs);
    restoreSysMsgs("compose_code_sys_msgs", mComposeCodeSysMsgs);
    restoreSysMsgs("append_sys_msgs", mAppendSysMsgs);
    restoreSysMsgs("fix_sys_msgs", mFixSysMsgs);
    restoreSysMsgs("remake_sys_msgs", mRemakeSysMsgs);
    restoreSysMsgs("learn_sys_msgs", mLearnSysMsgs);
    
    // Restore labels
    if (session.contains("stats_cost_text")) mSessionStatsBtn->setText(session["stats_cost_text"].toString());
    if (session.contains("stats_eco_text")) mEcoLabel->setText(session["stats_eco_text"].toString());
    if (session.contains("stats_wait_text")) mTotalWaitLabel->setText(session["stats_wait_text"].toString());
    if (session.contains("stats_ctx_text")) mContextLabel->setText(session["stats_ctx_text"].toString());
    if (session.contains("stats_ctx_value")) mContextBar->setValue(session["stats_ctx_value"].toInt());

    if (session.contains("openrouter_fast_model")) {
        QString fast = session["openrouter_fast_model"].toString().trimmed();
        if (!fast.isEmpty()) mOpenRouterFastModel = fast;
    }
    if (session.contains("openrouter_better_model")) {
        QString better = session["openrouter_better_model"].toString().trimmed();
        if (!better.isEmpty()) mOpenRouterBetterModel = better;
    }
    if (session.contains("openrouter_active_slot")) {
        mActiveOpenRouterSlot = (session["openrouter_active_slot"].toInt() == 1) ? 1 : 0;
    }
    if (mOpenRouterFastBtn) mOpenRouterFastBtn->setChecked(mActiveOpenRouterSlot == 0);
    if (mOpenRouterBetterBtn) mOpenRouterBetterBtn->setChecked(mActiveOpenRouterSlot == 1);

    QString model = session["model"].toString();
    if (model.startsWith("openrouter:")) {
        // The OR model list is fetched asynchronously and is usually still empty
        // during the initial restore, so also stash the ID for populateOpenRouterCombo().
        QString orId = model.mid(QString("openrouter:").length());
        if (mActiveOpenRouterSlot == 0) mOpenRouterFastModel = orId;
        else mOpenRouterBetterModel = orId;

        int orIdx = mOpenRouterCombo->findData(orId);
        applyOpenRouterModelToCombo(orId, orIdx >= 0);
        if (orIdx < 0) {
            mPendingOpenRouterModel = orId;
        }
        mProviderOpenRouterRadio->setChecked(true);
    } else {
        const QString& slotModel = (mActiveOpenRouterSlot == 0) ? mOpenRouterFastModel : mOpenRouterBetterModel;
        applyOpenRouterModelToCombo(slotModel, false);
        int mainIdx = mModelCombo->findText(model);
        if (mainIdx >= 0) {
            mModelCombo->setCurrentIndex(mainIdx);
            mProviderDirectRadio->setChecked(true);
        }
    }
    updateOpenRouterSlotTooltips();

    QString savedThinking = session.value("thinking_setting").toString();
    if (model.startsWith("openrouter:") && mOpenRouterModels.isEmpty() && !savedThinking.isEmpty()) {
        mPendingThinkingSetting = savedThinking;
    } else {
        mPendingThinkingSetting.clear();
    }
    updateParameterControlsForActiveModel(/*preserveUserTemp=*/false, savedThinking);
    
    if (session.contains("temperature") && mTempSlider->isEnabled()) {
        mTempSlider->setValue(session["temperature"].toInt());
    }

    if (session.contains("prompt_blocks") && session["prompt_blocks"].isArray()) {
        if (PromptNavBar* navBar = promptNavBar()) {
            Document* activeDoc = Main::instance()->documentManager()->activeDocument();
            if (activeDoc)
                navBar->restoreFromJsonArray(activeDoc, session["prompt_blocks"].toArray(), forceNavRestore);
        }
    }
    
    // Sync the raw log back to the backend
    if (session.contains("raw_log")) {
        QProcess proc;
        proc.setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
        QStringList args;
        QJsonObject data = basePayload();
        data["raw_log"] = session["raw_log"].toString();
        args << backendScriptPath() << "import_raw_session_log" << QJsonDocument(data).toJson(QJsonDocument::Compact);
        proc.start(pythonPath(), args);
        proc.waitForFinished(3000);
    }

    mFullStatusText = tr("Session restored from JSON.");
    mStatusBtn->setText(mFullStatusText);

    // Refresh live stats from the Python backend so labels show current values
    tryUpdateSessionStats();
}

void AiAssistWidget::onDocumentSaved(Document* doc) {
    if (!doc) return;
    saveSessionFor(doc);
}

void AiAssistWidget::onDocumentShown(Document* doc, int pos, int selLen) {
    Q_UNUSED(pos);
    Q_UNUSED(selLen);
    
    if (!doc) return;

    // If switching to a different file, save the outgoing session first
    if (mLastActiveDocument && mLastActiveDocument != doc) {
        saveSessionFor(mLastActiveDocument);
    }

    // Switch context: clear fields then restore from sidecar if it exists
    if (doc != mLastActiveDocument) {
        clearSessionFields();
        QString jsonPath = sessionFilePath(doc);
        if (QFileInfo::exists(jsonPath)) {
            restoreSessionFor(jsonPath);
        }
    }

    mLastActiveDocument = doc;
}

void AiAssistWidget::clearSessionFields() {
    // Prompts and plans
    mGenPrompt->clear();
    mGenPlanOutput->clear();
    mGenUseKb->setChecked(false);
    mGenIncludeEnding->setChecked(true);
    mDesignPrompt->clear();
    mDesignPlanOutput->clear();
    mDesignUseKb->setChecked(true);
    mComposePrompt->clear();
    mComposePlanOutput->clear();
    mComposeUseKb->setChecked(true);
    mCustomPrompt->clear();
    mCustomUseKb->setChecked(true);
    mAppendPrompt->clear();
    mAppendUseKb->setChecked(true);
    mAutoAppendLog->clear();
    mAppendQueue.clear();
    mDictationBlockIndex = 0;
    
    mXPrompt->clear();
    bool presetLean = true;
    bool presetKb = true;
    if (!mActiveXPresetName.isEmpty()) {
        for (const XAppendPreset& sp : mXAppendPresets) {
            if (sp.name == mActiveXPresetName) {
                presetLean = sp.leanPrompt;
                presetKb = sp.useKb;
                break;
            }
        }
    }
    if (mXUseKbCheck) {
        mXUseKbCheck->blockSignals(true);
        mXUseKbCheck->setChecked(presetKb);
        mXUseKbCheck->blockSignals(false);
    }
    if (mXLeanPromptCheck) {
        mXLeanPromptCheck->blockSignals(true);
        mXLeanPromptCheck->setChecked(presetLean);
        mXLeanPromptCheck->blockSignals(false);
    }
    if (mXAutoSwitchCheck) mXAutoSwitchCheck->setChecked(false);
    if (mXAutoFixCheck) mXAutoFixCheck->setChecked(true);
    if (mXAutoFixAttemptsCombo) mXAutoFixAttemptsCombo->setCurrentIndex(1); // 2 attempts
    mXAutoAppendLog->clear();
    mXAppendQueue.clear();
    mXDictationBlockIndex = 0;
    mXAppendRadio->setChecked(true);
    
    mFixBlock->clear();
    mFixStackTrace->clear();
    mRemakeBlock->clear();
    mRemakePrompt->clear();
    mLearnHistory->clear();
    mLearnChatHistory.clear();
    mKbBlock->clear();
    mKbDescription->clear();
    mCompositionState.clear();

    // Stats
    mSessionStatsBtn->setText(tr("$0.00"));
    mEcoLabel->setText(tr("Eco: --"));
    mTotalWaitLabel->setText(tr("Wait: 0.0s"));
    mContextLabel->setText(tr("Ctx: 0k"));
    mContextBar->setValue(0);
    mFullStatusText.clear();
    mStatusBtn->setText(QString());
    mXLastNavEntryId = 0;
    mXLastNavDoc = nullptr;
}

PromptNavBar* AiAssistWidget::promptNavBar() const {
    MainWindow* mw = MainWindow::instance();
    if (!mw || !mw->multiEditor())
        return nullptr;
    return mw->multiEditor()->promptNavBar();
}

int AiAssistWidget::registerPromptNavBlock(Document* doc, const QString& mode, const QString& prompt,
                                           int insertPos, const QString& codeText, const QString& model) {
    if (PromptNavBar* navBar = promptNavBar())
        return navBar->addEntry(doc, mode, prompt, insertPos, codeText, model);
    return 0;
}

void AiAssistWidget::removePromptNavEntry(Document* doc, int entryId) {
    if (PromptNavBar* navBar = promptNavBar())
        navBar->removeEntry(doc, entryId);
}

void AiAssistWidget::onImportSessionClicked() {
    Document* doc = Main::instance()->documentManager()->activeDocument();
    QString defaultDir = QDir::homePath();
    if (doc && !doc->filePath().isEmpty()) {
        defaultDir = QFileInfo(doc->filePath()).absolutePath();
    }

    QString fileName = QFileDialog::getOpenFileName(this,
        tr("Import AI Session"), defaultDir, tr("AI Session Files (*.ai-session.json)"));

    if (fileName.isEmpty()) return;

    QMessageBox::StandardButton res = QMessageBox::question(this, tr("Import Session"),
        tr("Would you like to import this session data into the current editor state?"),
        QMessageBox::Yes | QMessageBox::No);
    
    if (res == QMessageBox::Yes) {
        restoreSessionFor(fileName, true);
    }
}

void AiAssistWidget::onBootupClicked() {
    Main::instance()->documentManager()->create();
    Document* doc = Main::instance()->documentManager()->activeDocument();
    if (doc) {
        QTextCursor cursor(doc->textDocument());
        cursor.insertText(
            "//Run this to reference the default options of SuperCollider:\n"
            "o = Server.default.options;\n\n"
            "//Run this command to see all available output devices:\n"
            "ServerOptions.outDevices.inspect;\n\n"
            "//Then, set the exact name of the output device you'd like to use here:\n"
            "o.outDevice_(\"your-output-here\");\n\n"
            "//Do the same for input devices:\n"
            "ServerOptions.inDevices.inspect;\n"
            "o.inDevice_(\"your-input-here\");\n\n"
            "//Then, reboot the server\n"
            "Server.default.reboot;\n\n"
            "// If you run into too much trouble with sample rate mismatch and won't use inputs like a microphone, just the output, you can ignore the input bus for a quick work around:\n"
            "o.numInputBusChannels_(0);\n"
            "Server.default.reboot;\n"
        );
    }
}

void AiAssistWidget::onApiKeysClicked() {
    QDialog dlg(this);
    dlg.setWindowTitle(tr("Manage LLM API Keys"));
    dlg.resize(440, 220);

    QVBoxLayout* layout = new QVBoxLayout(&dlg);
    
    QFormLayout* form = new QFormLayout;
    QLineEdit* geminiInput = new QLineEdit;
    QLineEdit* anthropicInput = new QLineEdit;
    QLineEdit* openaiInput = new QLineEdit;
    QLineEdit* openrouterInput = new QLineEdit;
    QLineEdit* langchainInput = new QLineEdit;
    
    geminiInput->setEchoMode(QLineEdit::PasswordEchoOnEdit);
    anthropicInput->setEchoMode(QLineEdit::PasswordEchoOnEdit);
    openaiInput->setEchoMode(QLineEdit::PasswordEchoOnEdit);
    openrouterInput->setEchoMode(QLineEdit::PasswordEchoOnEdit);
    langchainInput->setEchoMode(QLineEdit::PasswordEchoOnEdit);

    form->addRow(tr("GEMINI_API_KEY:"), geminiInput);
    form->addRow(tr("ANTHROPIC_API_KEY:"), anthropicInput);
    form->addRow(tr("OPENAI_API_KEY:"), openaiInput);
    form->addRow(tr("OPENROUTER_API_KEY:"), openrouterInput);
    form->addRow(tr("LANGCHAIN_API_KEY:"), langchainInput);
    
    layout->addLayout(form);
    
    QString envPath = QFileInfo(backendScriptPath()).absolutePath() + QDir::separator() + ".env";
    QStringList existingLines;
    QFile file(envPath);
    if (file.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QTextStream in(&file);
        while (!in.atEnd()) {
            QString line = in.readLine();
            QString trimmed = line.trimmed();
            if (trimmed.startsWith(QChar(0xFEFF)))
                trimmed = trimmed.mid(1).trimmed();
            
            existingLines.append(line);
            
            int eqIdx = trimmed.indexOf('=');
            if (eqIdx == -1) continue;
            QString k = trimmed.left(eqIdx).trimmed();
            QString v = trimmed.mid(eqIdx + 1).trimmed();
            if ((v.startsWith('"') && v.endsWith('"') && v.length() >= 2) ||
                (v.startsWith(QChar('\'')) && v.endsWith(QChar('\'')) && v.length() >= 2)) {
                v = v.mid(1, v.length() - 2).trimmed();
            }
            
            if (k.compare("GEMINI_API_KEY", Qt::CaseInsensitive) == 0 ||
                k.compare("GOOGLE_API_KEY", Qt::CaseInsensitive) == 0) {
                geminiInput->setText(v);
            } else if (k.compare("ANTHROPIC_API_KEY", Qt::CaseInsensitive) == 0) {
                anthropicInput->setText(v);
            } else if (k.compare("OPENAI_API_KEY", Qt::CaseInsensitive) == 0) {
                openaiInput->setText(v);
            } else if (k.compare("OPENROUTER_API_KEY", Qt::CaseInsensitive) == 0) {
                openrouterInput->setText(v);
            } else if (k.compare("LANGCHAIN_API_KEY", Qt::CaseInsensitive) == 0) {
                langchainInput->setText(v);
            }
        }
        file.close();
    }
    
    if (geminiInput->text().isEmpty()) {
        QString v = QString::fromLocal8Bit(qgetenv("GEMINI_API_KEY")).trimmed();
        if (v.isEmpty()) v = QString::fromLocal8Bit(qgetenv("GOOGLE_API_KEY")).trimmed();
        geminiInput->setText(v);
    }
    if (anthropicInput->text().isEmpty()) {
        anthropicInput->setText(QString::fromLocal8Bit(qgetenv("ANTHROPIC_API_KEY")).trimmed());
    }
    if (openaiInput->text().isEmpty()) {
        openaiInput->setText(QString::fromLocal8Bit(qgetenv("OPENAI_API_KEY")).trimmed());
    }
    if (openrouterInput->text().isEmpty()) {
        openrouterInput->setText(QString::fromLocal8Bit(qgetenv("OPENROUTER_API_KEY")).trimmed());
    }
    if (langchainInput->text().isEmpty()) {
        langchainInput->setText(QString::fromLocal8Bit(qgetenv("LANGCHAIN_API_KEY")).trimmed());
    }
    
    QHBoxLayout* btns = new QHBoxLayout;
    btns->addStretch();
    QPushButton* cancelBtn = new QPushButton(tr("Cancel"));
    QPushButton* saveBtn = new QPushButton(tr("Save"));
    saveBtn->setDefault(true);
    btns->addWidget(cancelBtn);
    btns->addWidget(saveBtn);
    layout->addLayout(btns);
    
    connect(cancelBtn, &QPushButton::clicked, &dlg, &QDialog::reject);
    connect(saveBtn, &QPushButton::clicked, [&]() {
        QMap<QString, QString> newKeys;
        newKeys["GEMINI_API_KEY"] = geminiInput->text().trimmed();
        newKeys["ANTHROPIC_API_KEY"] = anthropicInput->text().trimmed();
        newKeys["OPENAI_API_KEY"] = openaiInput->text().trimmed();
        newKeys["OPENROUTER_API_KEY"] = openrouterInput->text().trimmed();
        newKeys["LANGCHAIN_API_KEY"] = langchainInput->text().trimmed();

        QStringList updatedLines;
        QSet<QString> handledKeys;
        for (const QString& rawLine : existingLines) {
            QString trimmed = rawLine.trimmed();
            if (trimmed.startsWith(QChar(0xFEFF)))
                trimmed = trimmed.mid(1).trimmed();
            int eqIdx = trimmed.indexOf('=');
            if (eqIdx != -1) {
                QString k = trimmed.left(eqIdx).trimmed().toUpper();
                if (newKeys.contains(k)) {
                    handledKeys.insert(k);
                    QString val = newKeys[k];
                    if (!val.isEmpty()) {
                        updatedLines.append(QString("%1=\"%2\"").arg(k, val));
                    }
                    continue;
                }
            }
            updatedLines.append(rawLine);
        }

        for (auto it = newKeys.begin(); it != newKeys.end(); ++it) {
            if (!handledKeys.contains(it.key()) && !it.value().isEmpty()) {
                updatedLines.append(QString("%1=\"%2\"").arg(it.key(), it.value()));
            }
        }

        QFile outFile(envPath);
        if (outFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
            QTextStream out(&outFile);
            for (const QString& l : updatedLines) {
                out << l << "\n";
            }
            outFile.close();

            for (auto it = newKeys.begin(); it != newKeys.end(); ++it) {
                qputenv(it.key().toUtf8().constData(), it.value().toUtf8());
            }

            if (mDaemonProcess) {
                mDaemonProcess->kill();
                mDaemonProcess->waitForFinished(500);
                delete mDaemonProcess;
                mDaemonProcess = nullptr;
                startDaemon();
            }

            if (!newKeys["OPENROUTER_API_KEY"].isEmpty()) {
                fetchOpenRouterModels();
            }

            QMessageBox::information(&dlg, tr("Saved"), tr("API keys updated globally."));
            dlg.accept();
        } else {
            QMessageBox::critical(&dlg, tr("Error"), tr("Could not write to .env file at ") + envPath);
        }
    });

    dlg.exec();
}

void AiAssistWidget::onDocumentClosed(Document* doc) {
    if (!doc) return;

    bool isActive = (doc == mLastActiveDocument);
    bool hadContent = isActive && hasSessionContent();
    QString fp = doc->filePath();

    // Clear fields and reset tracker if the closed document was the active one
    if (isActive) {
        clearSessionFields();
        mLastActiveDocument = nullptr;
    }

    // Warn if the document was unsaved and had session content
    if (fp.isEmpty() && hadContent) {
        QMessageBox::warning(this, tr("AI Session Lost"),
            tr("The AI session data (prompts, plan, composition state) for this unsaved file has been lost.\n\n"
               "To preserve AI session data, save the file before closing it."));
    }
}

void AiAssistWidget::createTabs() {
    // Tab 0: Cross-Append (default landing tab — multi-mode voice-driven performance)
    mTabWidget->addTab(createCrossAppendTab(), tr("X-Append"));

    // Tab 1: Post Window (the original)
    mTabWidget->addTab(mPostWindow, tr("Post"));

    // Tab 2: Generate
    mTabWidget->addTab(createGenerateTab(), tr("Generate"));

    // Tab 3: Compose (Fixed Timeline)
    mTabWidget->addTab(createComposeTab(), tr("Compose"));

    // Tab 4: Design (MIDI)
    mTabWidget->addTab(createDesignTab(), tr("Design"));

    // Tab 5: Custom
    mTabWidget->addTab(createCustomTab(), tr("Custom"));

    // Tab 6: Append
    mTabWidget->addTab(createAppendTab(), tr("Append"));

    // Tab 7: Fix
    mTabWidget->addTab(createFixTab(), tr("Fix"));

    // Tab 8: Remake
    mTabWidget->addTab(createRemakeTab(), tr("Remake"));

    // Tab 9: Learn -> Ask
    mTabWidget->addTab(createLearnTab(), tr("Ask"));

    // Tab 10: Add to KB
    mTabWidget->addTab(createAddKbTab(), tr("Add to KB"));

    mTabWidget->setCurrentIndex(0);

    // Initialize per-tab system message defaults (unified with sys_msgs_defaults.json)
    mGenPlanSysMsgs = QStringList{"base/system-instruction.md", "generate/system-instruction-oneshot-plan.md"};
    mGenCodeSysMsgs = QStringList{"base/system-instruction.md", "improvements/system-improvements.md", "generate/system-instruction-oneshot-gen.md"};
    mDesignPlanSysMsgs = QStringList{"design/system-instruction-oneshot-plan-design-v2.md"};
    mDesignCodeSysMsgs = QStringList{"design/system-instruction-oneshot-gen-design-v2.md", "improvements/system-improvements.md"};
    mComposePlanSysMsgs = QStringList{"compose/plan-v5.md"};
    mComposeCodeSysMsgs = QStringList{"compose/implement-v3.md", "improvements/system-improvements.md"};
    mAppendSysMsgs = QStringList{"append/system-instruction-incremental-v3.md", "improvements/system-improvements.md"};
    mFixSysMsgs = QStringList{"fix/system-instruction-fix.md", "improvements/system-improvements.md"};
    mRemakeSysMsgs = QStringList{"base/system-instruction.md", "improvements/system-improvements.md", "remake/system-instruction-remake.md"};
    mLearnSysMsgs = QStringList{"base/system-instruction.md", "learn/system-instruction-learn.md"};
    mCustomSelectedSysMsgs = QStringList{"base/system-instruction.md", "improvements/system-improvements.md"};

    // Override defaults from persistent JSON file
    loadSysMsgDefaults();
}

QWidget* AiAssistWidget::createGenerateTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Composition prompt:")));
    mGenPrompt = new QPlainTextEdit;
    mGenPrompt->setPlaceholderText(tr("Describe what you want to compose..."));
    mGenPrompt->setMaximumHeight(80);
    layout->addWidget(mGenPrompt);

    QHBoxLayout* planRow = new QHBoxLayout;
    mGenUseKb = new QCheckBox(tr("Use knowledge base"));
    mGenUseKb->setChecked(true);
    planRow->addWidget(mGenUseKb);
    
    mGenIncludeEnding = new QCheckBox(tr("Include Ending"));
    mGenIncludeEnding->setChecked(true); // Default to ending piece
    planRow->addWidget(mGenIncludeEnding);

    planRow->addStretch();
    mGenPlanSysBtn = new QPushButton(tr("Plan Msgs"));
    connect(mGenPlanSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onGenPlanSysClicked);
    planRow->addWidget(mGenPlanSysBtn);
    mGenCodeSysBtn = new QPushButton(tr("Code Msgs"));
    connect(mGenCodeSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onGenCodeSysClicked);
    planRow->addWidget(mGenCodeSysBtn);
    
    mGenPlanBtn = new QPushButton(tr("Plan"));
    connect(mGenPlanBtn, &QPushButton::clicked, this, &AiAssistWidget::onPlanClicked);
    planRow->addWidget(mGenPlanBtn);
    layout->addLayout(planRow);

    layout->addWidget(new QLabel(tr("Composition plan (editable):")));
    mGenPlanOutput = new QPlainTextEdit;
    mGenPlanOutput->setPlaceholderText(tr("Plan will appear here after clicking Plan..."));
    layout->addWidget(mGenPlanOutput, 1);

    mGenGenerateBtn = new QPushButton(tr("Generate"));
    connect(mGenGenerateBtn, &QPushButton::clicked, this, &AiAssistWidget::onGenerateClicked);
    layout->addWidget(mGenGenerateBtn);

    return tab;
}

QWidget* AiAssistWidget::createDesignTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Design prompt:")));
    mDesignPrompt = new QPlainTextEdit;
    mDesignPrompt->setPlaceholderText(tr("Describe the MIDI synthesizer you want to design..."));
    mDesignPrompt->setMaximumHeight(80);
    layout->addWidget(mDesignPrompt);

    QHBoxLayout* planRow = new QHBoxLayout;
    mDesignUseKb = new QCheckBox(tr("Use knowledge base"));
    mDesignUseKb->setChecked(true);
    planRow->addWidget(mDesignUseKb);
    
    planRow->addStretch();
    mDesignPlanSysBtn = new QPushButton(tr("Plan Msgs"));
    connect(mDesignPlanSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onDesignPlanSysClicked);
    planRow->addWidget(mDesignPlanSysBtn);
    mDesignCodeSysBtn = new QPushButton(tr("Code Msgs"));
    connect(mDesignCodeSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onDesignCodeSysClicked);
    planRow->addWidget(mDesignCodeSysBtn);
    
    mDesignPlanBtn = new QPushButton(tr("Plan"));
    connect(mDesignPlanBtn, &QPushButton::clicked, this, &AiAssistWidget::onDesignPlanClicked);
    planRow->addWidget(mDesignPlanBtn);
    layout->addLayout(planRow);

    layout->addWidget(new QLabel(tr("Design plan (editable):")));
    mDesignPlanOutput = new QPlainTextEdit;
    mDesignPlanOutput->setPlaceholderText(tr("Plan will appear here after clicking Plan..."));
    layout->addWidget(mDesignPlanOutput, 1);

    mDesignGenerateBtn = new QPushButton(tr("Design"));
    connect(mDesignGenerateBtn, &QPushButton::clicked, this, &AiAssistWidget::onDesignGenerateClicked);
    layout->addWidget(mDesignGenerateBtn);

    return tab;
}

QWidget* AiAssistWidget::createComposeTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Composition prompt (absolute time):")));
    mComposePrompt = new QPlainTextEdit;
    mComposePrompt->setPlaceholderText(tr("Describe a fixed-length composition with explicit timing..."));
    mComposePrompt->setMaximumHeight(80);
    layout->addWidget(mComposePrompt);

    QHBoxLayout* planRow = new QHBoxLayout;
    mComposeUseKb = new QCheckBox(tr("Use knowledge base"));
    mComposeUseKb->setChecked(true);
    planRow->addWidget(mComposeUseKb);

    planRow->addStretch();
    mComposePlanSysBtn = new QPushButton(tr("Plan Msgs"));
    connect(mComposePlanSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onComposePlanSysClicked);
    planRow->addWidget(mComposePlanSysBtn);
    mComposeCodeSysBtn = new QPushButton(tr("Code Msgs"));
    connect(mComposeCodeSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onComposeCodeSysClicked);
    planRow->addWidget(mComposeCodeSysBtn);

    mComposePlanBtn = new QPushButton(tr("Plan"));
    connect(mComposePlanBtn, &QPushButton::clicked, this, &AiAssistWidget::onComposePlanClicked);
    planRow->addWidget(mComposePlanBtn);
    layout->addLayout(planRow);

    layout->addWidget(new QLabel(tr("Composition plan — timeline & cue sheet (editable):")));
    mComposePlanOutput = new QPlainTextEdit;
    mComposePlanOutput->setPlaceholderText(tr("Cue sheet will appear here after clicking Plan..."));
    layout->addWidget(mComposePlanOutput, 1);

    mComposeGenerateBtn = new QPushButton(tr("Compose"));
    connect(mComposeGenerateBtn, &QPushButton::clicked, this, &AiAssistWidget::onComposeGenerateClicked);
    layout->addWidget(mComposeGenerateBtn);

    return tab;
}

QWidget* AiAssistWidget::createCustomTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Custom Prompt:")));
    mCustomPrompt = new QPlainTextEdit;
    mCustomPrompt->setPlaceholderText(tr("Type your prompt here..."));
    layout->addWidget(mCustomPrompt, 1);

    QHBoxLayout* row = new QHBoxLayout;
    mCustomUseKb = new QCheckBox(tr("Use knowledge base"));
    mCustomUseKb->setChecked(false);
    row->addWidget(mCustomUseKb);
    
    row->addStretch();
    mCustomSysBtn = new QPushButton(tr("Edit System Messages"));
    connect(mCustomSysBtn, &QPushButton::clicked, this, &AiAssistWidget::onCustomSysEditClicked);
    row->addWidget(mCustomSysBtn);
    layout->addLayout(row);

    mCustomGenerateBtn = new QPushButton(tr("Generate"));
    connect(mCustomGenerateBtn, &QPushButton::clicked, this, &AiAssistWidget::onCustomGenerateClicked);
    layout->addWidget(mCustomGenerateBtn);

    return tab;
}

QWidget* AiAssistWidget::createAppendTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("What should be added to the composition?")));
    mAppendPrompt = new QPlainTextEdit;
    mAppendPrompt->setPlaceholderText(tr("Describe the new element..."));
    layout->addWidget(mAppendPrompt, 1);

    QWidget* btnBar = new QWidget;
    FlowLayout* btnRow = new FlowLayout(btnBar, 0, 6, 3);
    mAutoExecuteCheck = new QCheckBox(tr("Auto-Execute"));
    mAutoExecuteCheck->setToolTip(tr("Automatically evaluate externally modified files"));
    connect(mAutoExecuteCheck, &QCheckBox::toggled, this, &AiAssistWidget::onAutoExecuteToggled);
    // Sync with current state
    mAutoExecuteCheck->setChecked(Main::instance()->documentManager()->isAutoEvaluateEnabled());
    btnRow->addWidget(mAutoExecuteCheck);
    
    mAppendUseKb = new QCheckBox(tr("Use KB"));
    mAppendUseKb->setChecked(true);
    mAppendUseKb->setToolTip(tr("Include knowledge base RAG context in the prompt"));
    btnRow->addWidget(mAppendUseKb);

    mAutoAppendCheck = new QCheckBox(tr("Auto-Append"));
    mAutoAppendCheck->setToolTip(tr("Automatically send each dictation block through the Append pipeline"));
    btnRow->addWidget(mAutoAppendCheck);
    
    mSystemMsgBtnApp = new QPushButton(tr("System Messages"));
    connect(mSystemMsgBtnApp, &QPushButton::clicked, this, &AiAssistWidget::onAppSysClicked);
    btnRow->addWidget(mSystemMsgBtnApp);

    mAppendBtn = new QPushButton(tr("Append"));
    connect(mAppendBtn, &QPushButton::clicked, this, &AiAssistWidget::onAppendClicked);
    btnRow->addWidget(mAppendBtn);

    layout->addWidget(btnBar);

    // --- Dictation controls row (second row) ---
    QHBoxLayout* dictRow = new QHBoxLayout;
    dictRow->setContentsMargins(0, 0, 0, 0);

    // Dictation Language selector
    mDictLangCombo = new QComboBox;
    mDictLangCombo->addItem(tr("Português (BR)"), QStringLiteral("pt"));
    mDictLangCombo->addItem(tr("English"), QStringLiteral("en"));
    mDictLangCombo->addItem(tr("Español"), QStringLiteral("es"));
    mDictLangCombo->addItem(tr("Auto-detect"), QStringLiteral(""));
    mDictLangCombo->setCurrentIndex(0); // Default to pt-BR
    mDictLangCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mDictLangCombo->setMinimumContentsLength(8);
    mDictLangCombo->setToolTip(tr("Dictation language for speech recognition"));
    dictRow->addWidget(mDictLangCombo);

    // Dictation Model selector
    mDictModelCombo = new QComboBox;
    mDictModelCombo->addItem(tr("large-v3-turbo (best)"), QStringLiteral("large-v3-turbo"));
    mDictModelCombo->addItem(tr("distil-large-v3 (EN only, 2x fast)"), QStringLiteral("distil-large-v3"));
    mDictModelCombo->addItem(tr("medium (accurate)"), QStringLiteral("medium"));
    mDictModelCombo->addItem(tr("small (balanced)"), QStringLiteral("small"));
    mDictModelCombo->addItem(tr("base (fast)"), QStringLiteral("base"));
    mDictModelCombo->addItem(tr("tiny (fastest)"), QStringLiteral("tiny"));
    mDictModelCombo->setCurrentIndex(0); // Default to large-v3-turbo
    mDictModelCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mDictModelCombo->setMinimumContentsLength(10);
    mDictModelCombo->setToolTip(tr("Whisper model size — larger = more accurate but slower and uses more RAM"));
    dictRow->addWidget(mDictModelCombo, 1);

    mDictateBtn = new QPushButton(tr("\xF0\x9F\x8E\xA4"));  // 🎤 emoji
    mDictateBtn->setFixedWidth(32);
    mDictateBtn->setToolTip(tr("Voice dictation — click to start/stop microphone transcription"));
    mDictateBtn->setStyleSheet(
        "QPushButton { font-size: 14px; padding: 2px; }"
        "QPushButton:checked { background-color: #c0392b; border: 2px solid #e74c3c; }");
    mDictateBtn->setCheckable(true);
    connect(mDictateBtn, &QPushButton::clicked, this, &AiAssistWidget::onDictateToggled);
    dictRow->addWidget(mDictateBtn);

    mDictateMuteBtn = new QPushButton(tr("\xF0\x9F\x94\x87"));  // 🔇 emoji
    mDictateMuteBtn->setFixedWidth(32);
    mDictateMuteBtn->setToolTip(tr("Mute dictation (pause transcription without stopping)"));
    mDictateMuteBtn->setStyleSheet(
        "QPushButton { font-size: 14px; padding: 2px; }"
        "QPushButton:checked { background-color: #f39c12; border: 2px solid #e67e22; }");
    mDictateMuteBtn->setCheckable(true);
    connect(mDictateMuteBtn, &QPushButton::clicked, this, &AiAssistWidget::onDictateMuteToggled);
    dictRow->addWidget(mDictateMuteBtn);

    layout->addLayout(dictRow);

    QHBoxLayout* micRow = new QHBoxLayout;
    micRow->setContentsMargins(0, 0, 0, 0);
    micRow->setSpacing(4);
    micRow->addWidget(new QLabel(tr("STT Mic:")));
    mDictMicCombo = new QComboBox;
    mDictMicCombo->addItem(tr("Auto (Best Hardware Mic)"), -1);
    mDictMicCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mDictMicCombo->setMinimumContentsLength(12);
    mDictMicCombo->setToolTip(tr("Select microphone input device for Speech-to-Text dictation"));
    connect(mDictMicCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        onMicSelectionChanged(mDictMicCombo);
    });
    micRow->addWidget(mDictMicCombo, 1);

    mDictMicRefreshBtn = new QPushButton(QStringLiteral("\xE2\x86\xBB")); // ↻
    mDictMicRefreshBtn->setFixedWidth(26);
    mDictMicRefreshBtn->setToolTip(tr("Refresh microphone input list"));
    connect(mDictMicRefreshBtn, &QPushButton::clicked, this, &AiAssistWidget::refreshAudioInputDevices);
    micRow->addWidget(mDictMicRefreshBtn);

    QLabel* nrLbl = new QLabel(tr("NR:"));
    nrLbl->setStyleSheet("QLabel { font-size: 9px; color: #bbb; margin-left: 4px; }");
    micRow->addWidget(nrLbl);

    mDictNrCombo = new QComboBox;
    mDictNrCombo->addItem(tr("Concert (AI)"), QStringLiteral("concert"));
    mDictNrCombo->addItem(tr("Studio (AI)"), QStringLiteral("studio"));
    mDictNrCombo->addItem(tr("Off"), QStringLiteral("off"));
    mDictNrCombo->setCurrentIndex(0);
    mDictNrCombo->setSizeAdjustPolicy(QComboBox::AdjustToContents);
    mDictNrCombo->setToolTip(tr("Live AI speech noise reduction (GTCRN neural denoiser + high-pass + Silero VAD) to suppress loudspeaker playback & audience noise"));
    connect(mDictNrCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        onNoiseReductionChanged(mDictNrCombo);
    });
    micRow->addWidget(mDictNrCombo);
    layout->addLayout(micRow);

    // --- Auto-Append Activity Log ---
    QLabel* logLabel = new QLabel(tr("Auto-Append Log:"));
    logLabel->setStyleSheet("QLabel { color: #888; font-size: 9px; margin-top: 2px; }");
    layout->addWidget(logLabel);

    mAutoAppendLog = new QTextEdit;
    mAutoAppendLog->setReadOnly(true);
    mAutoAppendLog->setMaximumHeight(100);
    mAutoAppendLog->setStyleSheet(
        "QTextEdit { background-color: #1a1a2e; color: #aaa; font-family: 'Consolas', 'Courier New', monospace; font-size: 9px; border: 1px solid #333; }");
    mAutoAppendLog->setPlaceholderText(tr("Auto-append pipeline activity will appear here..."));
    layout->addWidget(mAutoAppendLog);

    return tab;
}

// "append" -> "Append" (used for validation button labels / log messages)
static QString xModeLabel(const QString& mode) {
    if (mode.isEmpty()) return mode;
    return mode.left(1).toUpper() + mode.mid(1);
}

QWidget* AiAssistWidget::createCrossAppendTab() {
    QScrollArea* scroll = new QScrollArea;
    scroll->setWidgetResizable(true);
    scroll->setFrameShape(QFrame::NoFrame);
    scroll->setHorizontalScrollBarPolicy(Qt::ScrollBarAsNeeded);
    scroll->setVerticalScrollBarPolicy(Qt::ScrollBarAsNeeded);

    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);
    layout->setSpacing(4);

    layout->addWidget(new QLabel(tr("What should be added to the performance?")));
    mXPrompt = new QPlainTextEdit;
    mXPrompt->setMinimumHeight(60);
    mXPrompt->setPlaceholderText(tr("Speak or type — routed through the selected mode..."));
    layout->addWidget(mXPrompt, 1);

    // --- X-Append Model Presets bar (Budget / Balanced / Audacious / Speed / Custom) ---
    QHBoxLayout* presetRow = new QHBoxLayout;
    presetRow->setContentsMargins(0, 2, 0, 2);
    presetRow->setSpacing(4);

    QLabel* presetLbl = new QLabel(tr("Preset:"));
    presetLbl->setStyleSheet("font-weight: bold; font-size: 11px;");
    presetLbl->setToolTip(tr("Select a preset to configure Fast/Better models and active slots across all 4 X-Append modes at once."));
    presetRow->addWidget(presetLbl);

    mXPresetCombo = new QComboBox;
    mXPresetCombo->setObjectName(QStringLiteral("xAppendPresetCombo"));
    mXPresetCombo->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
    mXPresetCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mXPresetCombo->setMinimumContentsLength(10);
    connect(mXPresetCombo, QOverload<int>::of(&QComboBox::activated),
            this, &AiAssistWidget::onXPresetComboActivated);
    presetRow->addWidget(mXPresetCombo, 1);

    const QString presetBtnStyle = "QPushButton { padding: 2px 6px; font-size: 10px; }";
    mXPresetNewBtn = new QPushButton(tr("New..."));
    mXPresetNewBtn->setObjectName(QStringLiteral("xAppendPresetNewBtn"));
    mXPresetNewBtn->setStyleSheet(presetBtnStyle);
    mXPresetNewBtn->setToolTip(tr("Create a new X-Append preset (capturing the current 4-mode setup or picking custom models)"));
    connect(mXPresetNewBtn, &QPushButton::clicked, this, &AiAssistWidget::onXPresetNewClicked);
    presetRow->addWidget(mXPresetNewBtn);

    mXPresetEditBtn = new QPushButton(tr("Edit..."));
    mXPresetEditBtn->setObjectName(QStringLiteral("xAppendPresetEditBtn"));
    mXPresetEditBtn->setStyleSheet(presetBtnStyle);
    mXPresetEditBtn->setToolTip(tr("Edit the selected X-Append preset's per-mode Fast/Better models and active slots"));
    connect(mXPresetEditBtn, &QPushButton::clicked, this, &AiAssistWidget::onXPresetEditClicked);
    presetRow->addWidget(mXPresetEditBtn);

    mXPresetDeleteBtn = new QPushButton(tr("Del"));
    mXPresetDeleteBtn->setObjectName(QStringLiteral("xAppendPresetDeleteBtn"));
    mXPresetDeleteBtn->setStyleSheet(presetBtnStyle);
    mXPresetDeleteBtn->setToolTip(tr("Delete the selected X-Append preset"));
    connect(mXPresetDeleteBtn, &QPushButton::clicked, this, &AiAssistWidget::onXPresetDeleteClicked);
    presetRow->addWidget(mXPresetDeleteBtn);

    layout->addLayout(presetRow);

    // --- Validation buttons (Send / RAG with "P" presets) + mode selection ---
    // Grid columns: 0 = row label, 1..4 = Append / Compose / Design / Generate.
    // Each Send/RAG cell sits directly above its mode's radio button.
    loadXTestPrompts();
    QGridLayout* modeGrid = new QGridLayout;
    modeGrid->setContentsMargins(0, 0, 0, 0);
    modeGrid->setHorizontalSpacing(4);
    modeGrid->setVerticalSpacing(2);

    const QStringList xModes = { "append", "compose", "design", "generate" };
    for (int i = 0; i < xModes.size(); ++i) {
        const QString& m = xModes[i];
        const QString label = xModeLabel(m);
        modeGrid->addWidget(createXTestCell("send", m, tr("Send %1").arg(label)), 0, i + 1);
        modeGrid->addWidget(createXTestCell("rag", m, QString::fromUtf8("\xE2\x9A\xA1 %1").arg(label)), 1, i + 1);
    }

    QWidget* rowLabels = new QWidget;
    QVBoxLayout* rowLabelsLay = new QVBoxLayout(rowLabels);
    rowLabelsLay->setContentsMargins(0, 4, 0, 2);
    rowLabelsLay->setSpacing(3);
    QLabel* modeLabel = new QLabel(tr("Mode:"));
    QLabel* orLabel = new QLabel(tr("OR:"));
    orLabel->setToolTip(tr("Per-mode OpenRouter override.\nSelect Fast or Better to override the global top-menu model for that mode.\nClick the active button again to fall back to Global."));
    QLabel* statusSpacer = new QLabel;
    statusSpacer->setFixedHeight(16);
    rowLabelsLay->addWidget(modeLabel);
    rowLabelsLay->addWidget(orLabel);
    rowLabelsLay->addWidget(statusSpacer);
    modeGrid->addWidget(rowLabels, 2, 0);

    QButtonGroup* modeGroup = new QButtonGroup(this);
    mXAppendRadio = new QRadioButton(tr("Append [F1]"));
    mXAppendRadio->setToolTip(tr("Incremental block — adds a single element to the running composition (Shortcut: F1)"));
    mXAppendRadio->setChecked(true);

    mXComposeRadio = new QRadioButton(tr("Compose [F2]"));
    mXComposeRadio->setToolTip(tr("Fixed-timeline composition — plans and implements a full piece with movements (Shortcut: F2)"));

    mXDesignRadio = new QRadioButton(tr("Design [F3]"));
    mXDesignRadio->setToolTip(tr("Synthesizer design — creates a playable MIDI instrument (Shortcut: F3)"));

    mXGenerateRadio = new QRadioButton(tr("Generate [F4]"));
    mXGenerateRadio->setToolTip(tr("Open-ended generation — creates live-coding blocks (Shortcut: F4)"));

    QRadioButton* modeRadios[4] = { mXAppendRadio, mXComposeRadio, mXDesignRadio, mXGenerateRadio };
    for (int i = 0; i < xModes.size(); ++i) {
        const QString& m = xModes[i];
        QRadioButton* radio = modeRadios[i];
        modeGroup->addButton(radio);

        class ClickableModeBox : public QFrame {
        public:
            explicit ClickableModeBox(QRadioButton* targetRadio, QWidget* parent = nullptr)
                : QFrame(parent), mTargetRadio(targetRadio) {}
        protected:
            void mousePressEvent(QMouseEvent* event) override {
                if (mTargetRadio) mTargetRadio->setChecked(true);
                QFrame::mousePressEvent(event);
            }
        private:
            QRadioButton* mTargetRadio = nullptr;
        };

        QFrame* modeBox = new ClickableModeBox(radio);
        modeBox->setObjectName(QStringLiteral("xModeBox"));
        modeBox->setCursor(Qt::PointingHandCursor);
        modeBox->setStyleSheet(
            "#xModeBox { border: 1px solid #4e5663; border-radius: 4px; background-color: rgba(255, 255, 255, 0.02); }");
        QVBoxLayout* boxLay = new QVBoxLayout(modeBox);
        boxLay->setContentsMargins(4, 3, 4, 2);
        boxLay->setSpacing(3);
        boxLay->addWidget(radio);
        boxLay->addWidget(createXModeModelCell(m));

        QPushButton* statusBtn = new QPushButton(tr("Global"));
        statusBtn->setFlat(true);
        statusBtn->setCursor(Qt::PointingHandCursor);
        statusBtn->setFixedHeight(16);
        connect(statusBtn, &QPushButton::clicked, this, [this, m]() {
            selectXAppendModeRadio(m);
            onXModeModelConfigClicked(m);
        });
        mXModeModelOverrides[m].statusBtn = statusBtn;
        boxLay->addWidget(statusBtn);

        modeGrid->addWidget(modeBox, 2, i + 1);
    }

    for (int c = 1; c <= 4; ++c)
        modeGrid->setColumnStretch(c, 1);

    updateAllXModeModelUi();
    const QString savedXPresetName = mActiveXPresetName; // preserve across early sync (checkboxes not yet created)
    syncXPresetComboToCurrentModes();

    layout->addLayout(modeGrid);
    // --- Controls row (responsive FlowLayout) ---
    QWidget* btnBar = new QWidget;
    btnBar->setStyleSheet("QCheckBox { spacing: 3px; font-size: 10px; }");
    FlowLayout* btnRow = new FlowLayout(btnBar, 0, 4, 2);

    mXUseKbCheck = new QCheckBox(tr("Use KB [F6]"));
    mXUseKbCheck->setChecked(true);
    mXUseKbCheck->setToolTip(tr("Include knowledge base RAG context in the prompt (Shortcut: F6; F5 is reserved by SC-IDE Reload Document)"));
    connect(mXUseKbCheck, &QCheckBox::toggled, this, [this](bool) { onXCheckboxPresetSync(); });
    btnRow->addWidget(mXUseKbCheck);

    mXLeanPromptCheck = new QCheckBox(tr("Lean Prompt [F7]"));
    mXLeanPromptCheck->setChecked(true);
    mXLeanPromptCheck->setToolTip(tr("Use a single-step lean prompt for Compose, Design, and Generate (skipping the separate Plan step, like Append mode). Does not affect original prompts or other tabs. (Shortcut: F7)"));
    connect(mXLeanPromptCheck, &QCheckBox::toggled, this, [this](bool) { onXCheckboxPresetSync(); });
    btnRow->addWidget(mXLeanPromptCheck);

    mXAutoSwitchCheck = new QCheckBox(tr("Auto Switch [F8]"));
    mXAutoSwitchCheck->setChecked(false);
    mXAutoSwitchCheck->setToolTip(tr(
        "Use TypeSafe Jev via OpenRouter (~typesafe/jev-latest) to classify each X-Append prompt (voice typing, presets, or Submit)\n"
        "into Generate, Design, Compose, or Append before generation.\n"
        "Automatically updates the mode radio button for the active prompt and routes through that mode's system messages, Lean Prompt, model override, and Use KB settings.\n"
        "(Shortcut: F8)"));
    btnRow->addWidget(mXAutoSwitchCheck);

    mXAutoFixCheck = new QCheckBox(tr("Auto Fix [F9]"));
    mXAutoFixCheck->setChecked(true); // live default: recover bad generations before resorting to failsafe
    mXAutoFixCheck->setToolTip(tr("When parallel validation fails, automatically send the failed block and stack trace through the Fix pipeline and re-validate before falling back to RAG (Shortcut: F9)"));
    btnRow->addWidget(mXAutoFixCheck);

    // X-Append live performance keyboard shortcuts (Window-wide so they work even while editing code).
    // F5 is intentionally skipped because SC-IDE binds F5 to Reload Document / Help Browser Refresh.
    auto bindXShortcut = [this](Qt::Key key, std::function<void()> fn) {
        QShortcut* sc = new QShortcut(QKeySequence(key), this);
        sc->setContext(Qt::WindowShortcut);
        connect(sc, &QShortcut::activated, this, [fn = std::move(fn)]() { fn(); });
    };
    bindXShortcut(Qt::Key_F1, [this]() { selectXAppendModeRadio(QStringLiteral("append")); });
    bindXShortcut(Qt::Key_F2, [this]() { selectXAppendModeRadio(QStringLiteral("compose")); });
    bindXShortcut(Qt::Key_F3, [this]() { selectXAppendModeRadio(QStringLiteral("design")); });
    bindXShortcut(Qt::Key_F4, [this]() { selectXAppendModeRadio(QStringLiteral("generate")); });
    bindXShortcut(Qt::Key_F6, [this]() { if (mXUseKbCheck) mXUseKbCheck->toggle(); });
    bindXShortcut(Qt::Key_F7, [this]() { if (mXLeanPromptCheck) mXLeanPromptCheck->toggle(); });
    bindXShortcut(Qt::Key_F8, [this]() { if (mXAutoSwitchCheck) mXAutoSwitchCheck->toggle(); });
    bindXShortcut(Qt::Key_F9, [this]() { if (mXAutoFixCheck) mXAutoFixCheck->toggle(); });

    mXAutoFixAttemptsCombo = new QComboBox;
    for (int n = 1; n <= 5; ++n) {
        mXAutoFixAttemptsCombo->addItem(QString::number(n), n);
    }
    mXAutoFixAttemptsCombo->setCurrentIndex(1); // 2 attempts (benchmarked: Sol 75%->100%, Carbon 50%->100% only with fixes)
    mXAutoFixAttemptsCombo->setFixedWidth(36);
    mXAutoFixAttemptsCombo->setToolTip(tr("Maximum number of Auto Fix attempts (1-5) to generate valid code before falling back to the RAG failsafe"));
    btnRow->addWidget(mXAutoFixAttemptsCombo);

    // Restore saved preset's Lean/KB flags now that the checkboxes exist (early sync ran with them null).
    if (!savedXPresetName.isEmpty()) {
        for (const XAppendPreset& sp : mXAppendPresets) {
            if (sp.name == savedXPresetName) {
                mXLeanPromptCheck->blockSignals(true);
                mXLeanPromptCheck->setChecked(sp.leanPrompt);
                mXLeanPromptCheck->blockSignals(false);
                mXUseKbCheck->blockSignals(true);
                mXUseKbCheck->setChecked(sp.useKb);
                mXUseKbCheck->blockSignals(false);
                mActiveXPresetName = savedXPresetName;
                syncXPresetComboToCurrentModes();
                break;
            }
        }
    }

    mXMultitrackRecCheck = new QCheckBox(tr("Multitrack Rec"));
    {
        QSettings recSettings(QStringLiteral("SuperCollider"), QStringLiteral("PerfMixer"));
        mXMultitrackRecCheck->setChecked(recSettings.value(QStringLiteral("xAppendAutoRec"), true).toBool());
    }
    mXMultitrackRecCheck->setToolTip(tr(
        "Automatically record each Performance Mixer voice (plus Master Mix) to a multitrack buffer during the X-Append performance.\n"
        "Tracks entering later receive leading silence so all WAVs align at 00:00.\n"
        "You will be prompted to save or discard recordings at the end of the session.\n"
        "Configure buffer drive/folder in Server -> Multitrack Buffer Location..."));
    connect(mXMultitrackRecCheck, &QCheckBox::toggled, this, [](bool checked) {
        QSettings recSettings(QStringLiteral("SuperCollider"), QStringLiteral("PerfMixer"));
        recSettings.setValue(QStringLiteral("xAppendAutoRec"), checked);
    });
    btnRow->addWidget(mXMultitrackRecCheck);

    mXAppendBtn = new QPushButton(tr("Submit"));
    mXAppendBtn->setStyleSheet("QPushButton { padding: 2px 8px; }");
    connect(mXAppendBtn, &QPushButton::clicked, this, &AiAssistWidget::onXAppendClicked);
    btnRow->addWidget(mXAppendBtn);

    layout->addWidget(btnBar);

    // --- Performer Voice Live Audio Output row (persistent track across movements & clears) ---
    QHBoxLayout* voiceRow = new QHBoxLayout;
    voiceRow->setContentsMargins(0, 0, 0, 0);
    voiceRow->setSpacing(5);

    mXVoiceOutBtn = new QPushButton(tr("Voice Out: OFF"));
    mXVoiceOutBtn->setObjectName(QStringLiteral("xAppendVoiceOutBtn"));
    mXVoiceOutBtn->setCheckable(true);
    mXVoiceOutBtn->setChecked(false);
    mXVoiceOutBtn->setFixedHeight(22);
    mXVoiceOutBtn->setToolTip(tr(
        "Enable a persistent live audio track for the performer's voice (SoundIn -> Performance Mixer -> Master Out).\n"
        "Survives 'Obrigado.' clears and CmdPeriod, supports all 10 Mixer FX, and records to multitrack."));
    mXVoiceOutBtn->setStyleSheet(
        "QPushButton { background: #162426; color: #7fb3b3; border: 1px solid #2c4a4e; border-radius: 3px; font-size: 10px; font-weight: bold; padding: 0 8px; }"
        "QPushButton:hover { border-color: #1abc9c; }"
        "QPushButton:checked { background: #117864; color: #ffffff; border-color: #48c9b0; }");
    connect(mXVoiceOutBtn, &QPushButton::clicked, this, [this](bool on) {
        mXVoiceOutBtn->setText(on ? tr("Voice Out: ON") : tr("Voice Out: OFF"));
        emit performerVoiceEnabledRequested(on);
    });
    voiceRow->addWidget(mXVoiceOutBtn);

    mXVoiceInCombo = new QComboBox;
    mXVoiceInCombo->setObjectName(QStringLiteral("xAppendVoiceInCombo"));
    mXVoiceInCombo->setFixedHeight(22);
    mXVoiceInCombo->setToolTip(tr("Hardware audio input channel for Performer Voice (SoundIn.ar index)"));
    for (int ch = 0; ch < 4; ++ch)
        mXVoiceInCombo->addItem(tr("In %1").arg(ch + 1), ch);
    connect(mXVoiceInCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (idx >= 0)
            emit performerVoiceInputChannelRequested(mXVoiceInCombo->itemData(idx).toInt());
    });
    voiceRow->addWidget(mXVoiceInCombo);

    QLabel* voiceVolTitle = new QLabel(tr("Vol:"));
    voiceVolTitle->setStyleSheet("QLabel { font-size: 10px; color: #95a5a6; }");
    voiceRow->addWidget(voiceVolTitle);

    mXVoiceVolSlider = new QSlider(Qt::Horizontal);
    mXVoiceVolSlider->setObjectName(QStringLiteral("xAppendVoiceVolSlider"));
    mXVoiceVolSlider->setRange(-600, 120); // -60.0 dB to +12.0 dB
    mXVoiceVolSlider->setValue(0);
    mXVoiceVolSlider->setMinimumWidth(90);
    mXVoiceVolSlider->setToolTip(tr("Performer Voice live output volume (-60.0 dB to +12.0 dB)"));
    connect(mXVoiceVolSlider, &QSlider::valueChanged, this, [this](int val) {
        const float db = val / 10.0f;
        if (mXVoiceDbLabel)
            mXVoiceDbLabel->setText(db <= -59.9f ? QStringLiteral("-inf dB")
                                                 : QString("%1%2 dB").arg(db > 0.05f ? "+" : "").arg(db, 0, 'f', 1));
        emit performerVoiceVolumeDbRequested(db);
    });
    voiceRow->addWidget(mXVoiceVolSlider, 1);

    mXVoiceDbLabel = new QLabel(QStringLiteral("0.0 dB"));
    mXVoiceDbLabel->setStyleSheet("QLabel { font-size: 10px; font-family: 'Consolas', monospace; color: #76d7c4; min-width: 46px; }");
    voiceRow->addWidget(mXVoiceDbLabel);

    layout->addLayout(voiceRow);

    // --- Dictation controls row ---
    QHBoxLayout* dictRow = new QHBoxLayout;
    dictRow->setContentsMargins(0, 0, 0, 0);

    mXDictLangCombo = new QComboBox;
    mXDictLangCombo->addItem(tr("Português (BR)"), QStringLiteral("pt"));
    mXDictLangCombo->addItem(tr("English"), QStringLiteral("en"));
    mXDictLangCombo->addItem(tr("Español"), QStringLiteral("es"));
    mXDictLangCombo->addItem(tr("Auto-detect"), QStringLiteral(""));
    mXDictLangCombo->setCurrentIndex(0);
    mXDictLangCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mXDictLangCombo->setMinimumContentsLength(8);
    mXDictLangCombo->setToolTip(tr("Dictation language for speech recognition"));
    dictRow->addWidget(mXDictLangCombo);
    // Keep Append and X-Append STT language selectors in sync (default remains pt-BR)
    connect(mXDictLangCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (mDictLangCombo && mDictLangCombo->currentIndex() != idx) {
            mDictLangCombo->blockSignals(true);
            mDictLangCombo->setCurrentIndex(idx);
            mDictLangCombo->blockSignals(false);
        }
    });
    connect(mDictLangCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this](int idx) {
        if (mXDictLangCombo && mXDictLangCombo->currentIndex() != idx) {
            mXDictLangCombo->blockSignals(true);
            mXDictLangCombo->setCurrentIndex(idx);
            mXDictLangCombo->blockSignals(false);
        }
    });

    mXDictModelCombo = new QComboBox;
    mXDictModelCombo->addItem(tr("large-v3-turbo (best)"), QStringLiteral("large-v3-turbo"));
    mXDictModelCombo->addItem(tr("distil-large-v3 (EN only, 2x fast)"), QStringLiteral("distil-large-v3"));
    mXDictModelCombo->addItem(tr("medium (accurate)"), QStringLiteral("medium"));
    mXDictModelCombo->addItem(tr("small (balanced)"), QStringLiteral("small"));
    mXDictModelCombo->addItem(tr("base (fast)"), QStringLiteral("base"));
    mXDictModelCombo->addItem(tr("tiny (fastest)"), QStringLiteral("tiny"));
    mXDictModelCombo->setCurrentIndex(0);
    mXDictModelCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mXDictModelCombo->setMinimumContentsLength(10);
    mXDictModelCombo->setToolTip(tr("Whisper model size — larger = more accurate but slower"));
    dictRow->addWidget(mXDictModelCombo, 1);

    mXDictateBtn = new QPushButton(tr("\xF0\x9F\x8E\xA4"));  // 🎤 emoji
    mXDictateBtn->setFixedWidth(32);
    mXDictateBtn->setToolTip(tr("Voice dictation — click to start/stop microphone transcription"));
    mXDictateBtn->setStyleSheet(
        "QPushButton { font-size: 14px; padding: 2px; }"
        "QPushButton:checked { background-color: #c0392b; border: 2px solid #e74c3c; }");
    mXDictateBtn->setCheckable(true);
    connect(mXDictateBtn, &QPushButton::clicked, this, &AiAssistWidget::onXDictateToggled);
    dictRow->addWidget(mXDictateBtn);

    mXDictateMuteBtn = new QPushButton(tr("\xF0\x9F\x94\x87"));  // 🔇 emoji
    mXDictateMuteBtn->setFixedWidth(32);
    mXDictateMuteBtn->setToolTip(tr("Mute dictation (pause transcription without stopping)"));
    mXDictateMuteBtn->setStyleSheet(
        "QPushButton { font-size: 14px; padding: 2px; }"
        "QPushButton:checked { background-color: #f39c12; border: 2px solid #e67e22; }");
    mXDictateMuteBtn->setCheckable(true);
    connect(mXDictateMuteBtn, &QPushButton::clicked, this, &AiAssistWidget::onXDictateMuteToggled);
    dictRow->addWidget(mXDictateMuteBtn);

    layout->addLayout(dictRow);

    // --- Hardware Device Selection Row (STT Mic Input + Design Synth MIDI Controller) ---
    QHBoxLayout* devRow = new QHBoxLayout;
    devRow->setContentsMargins(0, 0, 0, 0);
    devRow->setSpacing(4);

    QLabel* xMicLbl = new QLabel(tr("STT Mic:"));
    xMicLbl->setStyleSheet("QLabel { font-size: 9px; color: #bbb; }");
    devRow->addWidget(xMicLbl);

    mXDictMicCombo = new QComboBox;
    mXDictMicCombo->addItem(tr("Auto (Best Hardware Mic)"), -1);
    mXDictMicCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mXDictMicCombo->setMinimumContentsLength(8);
    mXDictMicCombo->setToolTip(tr("Select microphone input device for performer voice STT transcription"));
    connect(mXDictMicCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        onMicSelectionChanged(mXDictMicCombo);
    });
    devRow->addWidget(mXDictMicCombo, 1);

    mXDictMicRefreshBtn = new QPushButton(QStringLiteral("\xE2\x86\xBB")); // ↻
    mXDictMicRefreshBtn->setFixedWidth(24);
    mXDictMicRefreshBtn->setToolTip(tr("Refresh available microphone input devices"));
    connect(mXDictMicRefreshBtn, &QPushButton::clicked, this, &AiAssistWidget::refreshAudioInputDevices);
    devRow->addWidget(mXDictMicRefreshBtn);

    QLabel* xNrLbl = new QLabel(tr("NR:"));
    xNrLbl->setStyleSheet("QLabel { font-size: 9px; color: #bbb; margin-left: 4px; }");
    devRow->addWidget(xNrLbl);

    mXDictNrCombo = new QComboBox;
    mXDictNrCombo->addItem(tr("Concert (AI)"), QStringLiteral("concert"));
    mXDictNrCombo->addItem(tr("Studio (AI)"), QStringLiteral("studio"));
    mXDictNrCombo->addItem(tr("Off"), QStringLiteral("off"));
    mXDictNrCombo->setCurrentIndex(0);
    mXDictNrCombo->setSizeAdjustPolicy(QComboBox::AdjustToContents);
    mXDictNrCombo->setToolTip(tr("Live AI speech noise reduction (GTCRN neural denoiser + high-pass + Silero VAD) to suppress loudspeaker playback & audience noise"));
    connect(mXDictNrCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        onNoiseReductionChanged(mXDictNrCombo);
    });
    devRow->addWidget(mXDictNrCombo);

    QLabel* xMidiLbl = new QLabel(tr("Design MIDI:"));
    xMidiLbl->setStyleSheet("QLabel { font-size: 9px; color: #bbb; margin-left: 4px; }");
    devRow->addWidget(xMidiLbl);

    mXDesignMidiCombo = new QComboBox;
    mXDesignMidiCombo->addItem(tr("Auto (loopMIDI / BeatStep / HW)"), QStringLiteral("auto"));
    mXDesignMidiCombo->addItem(tr("All MIDI Controllers (Omni)"), QStringLiteral("omni"));
    mXDesignMidiCombo->setSizeAdjustPolicy(QComboBox::AdjustToMinimumContentsLengthWithIcon);
    mXDesignMidiCombo->setMinimumContentsLength(8);
    mXDesignMidiCombo->setToolTip(tr("Select MIDI controller routed to generated Design synthesizers (applies to new & running synths)"));
    connect(mXDesignMidiCombo, QOverload<int>::of(&QComboBox::currentIndexChanged), this, [this]() {
        if (mUpdatingDeviceCombos) return;
        onDesignMidiSelectionChanged(mXDesignMidiCombo->currentData().toString());
    });
    devRow->addWidget(mXDesignMidiCombo, 1);

    mXDesignMidiRefreshBtn = new QPushButton(QStringLiteral("\xE2\x86\xBB")); // ↻
    mXDesignMidiRefreshBtn->setFixedWidth(24);
    mXDesignMidiRefreshBtn->setToolTip(tr("Refresh SuperCollider MIDI input controllers"));
    connect(mXDesignMidiRefreshBtn, &QPushButton::clicked, this, &AiAssistWidget::refreshDesignMidiControllers);
    devRow->addWidget(mXDesignMidiRefreshBtn);

    layout->addLayout(devRow);

    // --- Parallel Validation Server status & observable console ---
    QWidget* valBar = new QWidget;
    FlowLayout* valRow = new FlowLayout(valBar, 0, 5, 2);
    valRow->setContentsMargins(0, 2, 0, 0);

    QLabel* valTitle = new QLabel(tr("Val Server (57111):"));
    valTitle->setStyleSheet("QLabel { color: #888; font-size: 9px; font-weight: bold; }");
    valRow->addWidget(valTitle);

    mValServerStatusLabel = new QLabel(tr("Booting..."));
    mValServerStatusLabel->setStyleSheet(
        "QLabel { background-color: #2c3e50; color: #f39c12; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    mValServerStatusLabel->setToolTip(tr("Parallel SuperCollider validation server status (isolated sclang + muted server on UDP port 57111)"));
    valRow->addWidget(mValServerStatusLabel);

    mValServerConsoleToggleBtn = new QPushButton(tr("Val Console"));
    mValServerConsoleToggleBtn->setCheckable(true);
    mValServerConsoleToggleBtn->setChecked(false);
    mValServerConsoleToggleBtn->setStyleSheet("QPushButton { font-size: 9px; padding: 1px 6px; }");
    mValServerConsoleToggleBtn->setToolTip(tr("Show/hide live stdout & stderr from the parallel validation server"));
    valRow->addWidget(mValServerConsoleToggleBtn);

    mValServerRestartBtn = new QPushButton(tr("Restart Val"));
    mValServerRestartBtn->setStyleSheet("QPushButton { font-size: 9px; padding: 1px 6px; }");
    mValServerRestartBtn->setToolTip(tr("Restart the parallel SuperCollider validation server"));
    connect(mValServerRestartBtn, &QPushButton::clicked, this, [this]() {
        mXAutoAppendLog->append("<span style='color:#f39c12;'>[VAL-SERVER]</span> Restarting parallel validation server...");
        stopValidationServer();
        startValidationServer();
    });
    valRow->addWidget(mValServerRestartBtn);

    mXComposeFailsafeTimerLabel = new QLabel;
    mXComposeFailsafeTimerLabel->setVisible(false);
    mXComposeFailsafeTimerLabel->setStyleSheet(
        "QLabel { background-color: #4a235a; color: #f8c471; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    mXComposeFailsafeTimerLabel->setToolTip(tr("Regressive countdown showing remaining fixed-length duration of the active Compose failsafe score"));
    valRow->addWidget(mXComposeFailsafeTimerLabel);

    layout->addWidget(valBar);

    mValServerConsole = new QTextEdit;
    mValServerConsole->setReadOnly(true);
    mValServerConsole->setMaximumHeight(95);
    mValServerConsole->setVisible(false);
    mValServerConsole->setStyleSheet(
        "QTextEdit { background-color: #111822; color: #7fb3d5; font-family: 'Consolas', 'Courier New', monospace; font-size: 9px; border: 1px solid #2c3e50; }");
    mValServerConsole->setPlaceholderText(tr("Parallel validation server (port 57111) output will appear here..."));
    connect(mValServerConsoleToggleBtn, &QPushButton::toggled, mValServerConsole, &QWidget::setVisible);
    layout->addWidget(mValServerConsole);

    // --- Activity Log ---
    QLabel* logLabel = new QLabel(tr("Cross-Append Log:"));
    logLabel->setStyleSheet("QLabel { color: #888; font-size: 9px; margin-top: 2px; }");
    layout->addWidget(logLabel);

    mXAutoAppendLog = new QTextEdit;
    mXAutoAppendLog->setReadOnly(true);
    mXAutoAppendLog->setMinimumHeight(42);
    mXAutoAppendLog->setMaximumHeight(68);
    mXAutoAppendLog->setStyleSheet(
        "QTextEdit { background-color: #1a1a2e; color: #aaa; font-family: 'Consolas', 'Courier New', monospace; font-size: 9px; border: 1px solid #333; }");
    mXAutoAppendLog->setPlaceholderText(tr("Cross-append pipeline activity will appear here..."));
    layout->addWidget(mXAutoAppendLog);

    scroll->setWidget(tab);
    return scroll;
}

QWidget* AiAssistWidget::createFixTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Latest run code block:")));
    mFixBlock = new QPlainTextEdit;
    mFixBlock->setPlaceholderText(tr("(auto-populated when you evaluate code)"));
    layout->addWidget(mFixBlock, 1);

    layout->addWidget(new QLabel(tr("Stack trace / error:")));
    mFixStackTrace = new QPlainTextEdit;
    mFixStackTrace->setReadOnly(true);
    mFixStackTrace->setPlaceholderText(tr("(auto-populated from post window errors)"));
    layout->addWidget(mFixStackTrace, 1);

    QHBoxLayout* btnRow = new QHBoxLayout;
    btnRow->addStretch();
    mSystemMsgBtnFix = new QPushButton(tr("System Messages"));
    connect(mSystemMsgBtnFix, &QPushButton::clicked, this, &AiAssistWidget::onFixSysClicked);
    btnRow->addWidget(mSystemMsgBtnFix);

    mFixBtn = new QPushButton(tr("Fix"));
    connect(mFixBtn, &QPushButton::clicked, this, &AiAssistWidget::onFixClicked);
    btnRow->addWidget(mFixBtn);
    layout->addLayout(btnRow);

    return tab;
}

QWidget* AiAssistWidget::createRemakeTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Latest run code block:")));
    mRemakeBlock = new QPlainTextEdit;
    mRemakeBlock->setPlaceholderText(tr("(auto-populated when you evaluate code)"));
    layout->addWidget(mRemakeBlock, 1);

    layout->addWidget(new QLabel(tr("How should this be changed?")));
    mRemakePrompt = new QPlainTextEdit;
    mRemakePrompt->setPlaceholderText(tr("Describe the aesthetic changes..."));
    mRemakePrompt->setMaximumHeight(80);
    layout->addWidget(mRemakePrompt);

    QHBoxLayout* btnRow = new QHBoxLayout;
    btnRow->addStretch();
    mSystemMsgBtnRem = new QPushButton(tr("System Messages"));
    connect(mSystemMsgBtnRem, &QPushButton::clicked, this, &AiAssistWidget::onRemSysClicked);
    btnRow->addWidget(mSystemMsgBtnRem);

    mRemakeBtn = new QPushButton(tr("Send"));
    connect(mRemakeBtn, &QPushButton::clicked, this, &AiAssistWidget::onRemakeClicked);
    btnRow->addWidget(mRemakeBtn);
    layout->addLayout(btnRow);

    return tab;
}

QWidget* AiAssistWidget::createLearnTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Chat:")));
    mLearnHistory = new QPlainTextEdit;
    mLearnHistory->setReadOnly(true);
    mLearnHistory->setPlaceholderText(tr("Ask questions about SuperCollider..."));
    layout->addWidget(mLearnHistory, 1);

    QHBoxLayout* inputRow = new QHBoxLayout;
    mLearnPrompt = new QLineEdit;
    mLearnPrompt->setPlaceholderText(tr("Type your question..."));
    connect(mLearnPrompt, &QLineEdit::returnPressed, this, &AiAssistWidget::onLearnSendClicked);
    inputRow->addWidget(mLearnPrompt);
    
    mSystemMsgBtnLearn = new QPushButton(tr("System Messages"));
    connect(mSystemMsgBtnLearn, &QPushButton::clicked, this, &AiAssistWidget::onLearnSysClicked);
    inputRow->addWidget(mSystemMsgBtnLearn);

    mLearnSendBtn = new QPushButton(tr("Send"));
    connect(mLearnSendBtn, &QPushButton::clicked, this, &AiAssistWidget::onLearnSendClicked);
    inputRow->addWidget(mLearnSendBtn);
    layout->addLayout(inputRow);

    return tab;
}

QWidget* AiAssistWidget::createAddKbTab() {
    QWidget* tab = new QWidget;
    QVBoxLayout* layout = new QVBoxLayout(tab);
    layout->setContentsMargins(4, 4, 4, 4);

    layout->addWidget(new QLabel(tr("Latest run code block:")));
    mKbBlock = new QPlainTextEdit;
    mKbBlock->setPlaceholderText(tr("(auto-populated when you evaluate code)"));
    layout->addWidget(mKbBlock, 1);

    layout->addWidget(new QLabel(tr("Description:")));
    mKbDescription = new QPlainTextEdit;
    mKbDescription->setPlaceholderText(tr("Describe this code block..."));
    mKbDescription->setMaximumHeight(80);
    layout->addWidget(mKbDescription);

    QHBoxLayout* btnRow = new QHBoxLayout;
    mKbAddBtn = new QPushButton(tr("Add"));
    connect(mKbAddBtn, &QPushButton::clicked, this, &AiAssistWidget::onAddKbClicked);
    btnRow->addWidget(mKbAddBtn);
    mKbConsumeBtn = new QPushButton(tr("Consume KB"));
    connect(mKbConsumeBtn, &QPushButton::clicked, this, &AiAssistWidget::onConsumeKbClicked);
    btnRow->addWidget(mKbConsumeBtn);
    
    QPushButton* editBtn = new QPushButton(tr("Edit KB Sources"));
    connect(editBtn, &QPushButton::clicked, this, &AiAssistWidget::onKbSourceEditClicked);
    btnRow->addWidget(editBtn);
    
    btnRow->addStretch();
    layout->addLayout(btnRow);

    return tab;
}

// --- State updates ---

void AiAssistWidget::setLastEvaluatedCode(const QString& code) {
    mLastEvaluatedCode = code;
    mLastStackTrace.clear(); // Clear previous error when new code is evaluated
    updateLatestBlockFields();

    if (!code.trimmed().isEmpty()) {
        QString inferredMode = QStringLiteral("append");
        if (code.contains(QStringLiteral("MIDIdef.")) || code.contains(QStringLiteral("~synthGroup"))
            || code.contains(QStringLiteral("~ccVals")) || code.contains(QStringLiteral("subtractiveDesign"))) {
            inferredMode = QStringLiteral("design");
        } else if (code.contains(QStringLiteral("Tdef(")) || code.contains(QStringLiteral("~synthBus"))) {
            inferredMode = QStringLiteral("compose");
        } else if (code.contains(QStringLiteral("/// [GENERATE"), Qt::CaseInsensitive)) {
            inferredMode = QStringLiteral("generate");
        }
        emit xAppendEvaluated(inferredMode, 0, code);
    }
}

void AiAssistWidget::onPostWindowText(const QString& text) {
    // Detect error patterns in post window output
    bool isError = false;
    if (text.contains("WARNING:", Qt::CaseInsensitive) || text.contains("INFO:", Qt::CaseInsensitive)) {
        // Ignore warnings and info logs
        isError = false;
    } else if (text.contains("ERROR:", Qt::CaseInsensitive)
        || text.contains("Exception", Qt::CaseSensitive)
        || text.contains("syntax error", Qt::CaseInsensitive)
        || text.startsWith("!")) {
        isError = true;
    }
    
    if (isError) {
        // Always accumulate error text first so Fix tab & Auto-Fix have the full trace
        if (mLastStackTrace.length() > 4000)
            mLastStackTrace.clear(); // Prevent unbounded growth
        mLastStackTrace += text;
        updateLatestBlockFields();

        if (mWaitingForErrorCheck && !mRagFallbackCode.isEmpty()) {
            mWaitingForErrorCheck = false;
            mErrorCheckTimer->stop();

            // If this is an X-Append evaluation with Auto-Fix enabled and attempts remaining,
            // defer the RAG failsafe and route through Auto-Fix instead (waiting 80ms to collect
            // all lines of the stack trace from sclang/scsynth).
            if (mXErrorCheckInFlight && mXAutoFixCheck && mXAutoFixCheck->isChecked()
                && mXCurrentFixAttempt < mXCurrentMaxFixAttempts) {
                if (mXPostErrorFixTimer)
                    mXPostErrorFixTimer->start(80);
                return;
            }

            mXErrorCheckInFlight = false;
            applyRagFallback();
        }
    }
}

void AiAssistWidget::updateLatestBlockFields() {
    // Update all read-only "latest block" fields across tabs
    mFixBlock->setPlainText(mLastEvaluatedCode);
    mFixStackTrace->setPlainText(mLastStackTrace);
    mRemakeBlock->setPlainText(mLastEvaluatedCode);
    mKbBlock->setPlainText(mLastEvaluatedCode);
}

// --- Process management ---

QString AiAssistWidget::pythonPath() const {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    
    // Windows venv
    QString venvWin = scriptDir.filePath(".venv/Scripts/python.exe");
    if (QFileInfo::exists(venvWin)) return venvWin;
    
    // Unix venv
    QString venvUnix = scriptDir.filePath(".venv/bin/python");
    if (QFileInfo::exists(venvUnix)) return venvUnix;
    
    // Fallback
    return "python";
}

QString AiAssistWidget::backendScriptPath() const {
    QDir current(QApplication::applicationDirPath());
    // Walk up the directory tree up to 6 levels to find sc-gen-rag
    for (int i = 0; i < 6; ++i) {
        QString testPath = current.filePath("sc-gen-rag/gui_backend.py");
        if (QFileInfo::exists(testPath))
            return QFileInfo(testPath).absoluteFilePath();
        current.cdUp();
    }
    // Last resort: assume it's in the working directory
    return "gui_backend.py";
}

void AiAssistWidget::setProcessingState(bool processing) {
    if (processing) {
        mFullStatusText = tr("Processing...");
        mStatusBtn->setText(mFullStatusText);
    } else {
        mFullStatusText.clear();
        mStatusBtn->setText("");
    }
    // Disable all buttons during processing
    mGenPlanBtn->setEnabled(!processing);
    mGenGenerateBtn->setEnabled(!processing);
    if (mDesignPlanBtn) mDesignPlanBtn->setEnabled(!processing);
    if (mDesignGenerateBtn) mDesignGenerateBtn->setEnabled(!processing);
    mComposePlanBtn->setEnabled(!processing);
    mComposeGenerateBtn->setEnabled(!processing);
    mCustomGenerateBtn->setEnabled(!processing);
    mAppendBtn->setEnabled(!processing);
    // Keep X-Append Send button enabled during Two-Lane parallel processing so fast Append
    // prompts can be dispatched while a heavy Compose/Design/Generate job is in flight.
    if (mXAppendBtn) mXAppendBtn->setEnabled(true);
    mFixBtn->setEnabled(!processing);
    mRemakeBtn->setEnabled(!processing);
    mLearnSendBtn->setEnabled(!processing);
    mKbAddBtn->setEnabled(!processing);
    mKbConsumeBtn->setEnabled(!processing);
    updateCancelButtonState();
}

void AiAssistWidget::updateCancelButtonState() {
    const int parallelCount = mParallelJobs.size();
    const bool inFlight = mDaemonBusy
                       || (parallelCount > 0)
                       || (mCurrentProcess != nullptr)
                       || mValidationBusy
                       || mXFallbackInFlight
                       || mXErrorCheckInFlight
                       || mWaitingForErrorCheck;
    const int activeCount = parallelCount + ((mDaemonBusy || mCurrentProcess != nullptr) ? 1 : 0);
    const int queuedCount = mAppendQueue.size() + mXAppendQueue.size();
    const bool active = inFlight || (queuedCount > 0);
    if (mCancelBtn) {
        mCancelBtn->setEnabled(active);
    }
    if (mQueueBtn) {
        if (activeCount > 1 && queuedCount > 0) {
            mQueueBtn->setText(tr("Queue (%1* +%2)").arg(activeCount).arg(queuedCount));
            mQueueBtn->setStyleSheet(
                "QPushButton { background-color: #145a32; color: #abebc6; font-weight: bold; font-size: 9px; padding: 1px 8px; border-radius: 3px; border: 1px solid #2ecc71; }"
                "QPushButton:hover { background-color: #1e8449; color: white; }");
        } else if (activeCount > 1) {
            mQueueBtn->setText(tr("Queue (%1*)").arg(activeCount));
            mQueueBtn->setStyleSheet(
                "QPushButton { background-color: #145a32; color: #abebc6; font-weight: bold; font-size: 9px; padding: 1px 8px; border-radius: 3px; border: 1px solid #2ecc71; }"
                "QPushButton:hover { background-color: #1e8449; color: white; }");
        } else if (queuedCount > 0) {
            mQueueBtn->setText(tr("Queue (%1)").arg(queuedCount));
            mQueueBtn->setStyleSheet(
                "QPushButton { background-color: #1b4f72; color: #aed6f1; font-weight: bold; font-size: 9px; padding: 1px 8px; border-radius: 3px; border: 1px solid #2e86c1; }"
                "QPushButton:hover { background-color: #2874a6; color: white; }");
        } else if (inFlight) {
            mQueueBtn->setText(tr("Queue (1*)"));
            mQueueBtn->setStyleSheet(
                "QPushButton { background-color: #145a32; color: #abebc6; font-weight: bold; font-size: 9px; padding: 1px 8px; border-radius: 3px; border: 1px solid #27ae60; }"
                "QPushButton:hover { background-color: #1e8449; color: white; }");
        } else {
            mQueueBtn->setText(tr("Queue"));
            mQueueBtn->setStyleSheet(
                "QPushButton { background-color: #2c3e50; color: #bdc3c7; font-size: 9px; padding: 1px 8px; border-radius: 3px; border: 1px solid #444; }"
                "QPushButton:hover { background-color: #34495e; color: white; }");
        }
    }
}

void AiAssistWidget::cancelActivePromptOnly() {
    const bool inFlight = mDaemonBusy
        || (mCurrentProcess != nullptr)
        || mValidationBusy
        || mXFallbackInFlight
        || mXErrorCheckInFlight
        || mWaitingForErrorCheck;
    if (!inFlight) return;

    const int cancelledReqId = mActiveRequestId;
    mActiveRequestId = 0;
    mCurrentCallback = nullptr;
    mDaemonBusy = false;
    mXFallbackInFlight = false;

    if (mErrorCheckTimer) mErrorCheckTimer->stop();
    if (mXPostErrorFixTimer) mXPostErrorFixTimer->stop();
    mWaitingForErrorCheck = false;
    mXErrorCheckInFlight = false;
    mXCurrentCandidateCode.clear();
    mXLastInsertedChunk.clear();
    mXLastNavEntryId = 0;
    mXLastNavDoc = nullptr;
    mRagFallbackCode.clear();
    mPendingFallbackMode.clear();

    clearActiveStreamPreview();
    finishXPromptTimer(QStringLiteral("#e67e22"));

    if (mValidationBusy) {
        mValidationBusy = false;
        mValidationCallback = nullptr;
        if (mValidationTimeoutTimer) mValidationTimeoutTimer->stop();
    }
    if (mCurrentProcess) {
        QProcess* proc = mCurrentProcess;
        mCurrentProcess = nullptr;
        proc->disconnect(this);
        proc->kill();
        proc->deleteLater();
    }
    if (mDaemonProcess && mDaemonReady) {
        QJsonObject cancelCmd;
        cancelCmd["command"] = QStringLiteral("cancel");
        if (cancelledReqId != 0) cancelCmd["request_id"] = cancelledReqId;
        mDaemonProcess->write(QJsonDocument(cancelCmd).toJson(QJsonDocument::Compact) + "\n");
    }

    if (mXAutoAppendLog) {
        mXAutoAppendLog->append(QStringLiteral("<span style='color:#e67e22;'>[QUEUE]</span> Active prompt cancelled — continuing remaining queue..."));
    }
    setProcessingState(false);
    updateCancelButtonState();
    processAppendQueue();
    processXAppendQueue();
}

void AiAssistWidget::onQueueClicked() {
    QDialog dlg(this);
    dlg.setWindowTitle(tr("Prompt Queue & Status"));
    dlg.resize(620, 380);

    QVBoxLayout* root = new QVBoxLayout(&dlg);
    root->setContentsMargins(10, 10, 10, 10);
    root->setSpacing(6);

    QLabel* headerLbl = new QLabel(&dlg);
    headerLbl->setStyleSheet("QLabel { font-weight: bold; color: #ddd; font-size: 11px; }");
    root->addWidget(headerLbl);

    QScrollArea* scroll = new QScrollArea(&dlg);
    scroll->setWidgetResizable(true);
    scroll->setFrameShape(QFrame::StyledPanel);
    QWidget* listContainer = new QWidget;
    QVBoxLayout* listLayout = new QVBoxLayout(listContainer);
    listLayout->setContentsMargins(6, 6, 6, 6);
    listLayout->setSpacing(4);
    listLayout->addStretch();
    scroll->setWidget(listContainer);
    root->addWidget(scroll, 1);

    QHBoxLayout* btnRow = new QHBoxLayout;
    QPushButton* clearQueuedBtn = new QPushButton(tr("Clear Queued"), &dlg);
    clearQueuedBtn->setToolTip(tr("Remove all pending prompts from the queue while letting the active prompt finish."));
    QPushButton* cancelAllBtn = new QPushButton(tr("Cancel All"), &dlg);
    cancelAllBtn->setStyleSheet("QPushButton { background-color: #c0392b; color: white; font-weight: bold; padding: 3px 10px; border-radius: 3px; }");
    QPushButton* closeBtn = new QPushButton(tr("Close"), &dlg);
    btnRow->addWidget(clearQueuedBtn);
    btnRow->addWidget(cancelAllBtn);
    btnRow->addStretch();
    btnRow->addWidget(closeBtn);
    root->addLayout(btnRow);

    auto rebuildList = [this, headerLbl, listLayout, clearQueuedBtn, cancelAllBtn]() {
        while (listLayout->count() > 0) {
            QLayoutItem* item = listLayout->takeAt(0);
            if (item->widget()) item->widget()->deleteLater();
            delete item;
        }

        const int parallelCount = mParallelJobs.size();
        const bool singleInFlight = mDaemonBusy || (mCurrentProcess != nullptr) || mValidationBusy
                                 || mXFallbackInFlight || mXErrorCheckInFlight || mWaitingForErrorCheck;
        const bool inFlight = (parallelCount > 0) || singleInFlight;
        const int activeDisplayCount = parallelCount + (singleInFlight ? 1 : 0);
        const int totalQueued = mXAppendQueue.size() + mAppendQueue.size();
        headerLbl->setText(tr("Active: %1  |  Queued: %2  (Two-Lane Parallel · Strategy B)")
            .arg(activeDisplayCount).arg(totalQueued));
        clearQueuedBtn->setEnabled(totalQueued > 0);
        cancelAllBtn->setEnabled(inFlight || totalQueued > 0);

        const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();

        // 1a. Parallel Two-Lane active jobs (Heavy Lane + Fast Lane)
        QList<int> parallelIds = mParallelJobs.keys();
        std::sort(parallelIds.begin(), parallelIds.end());
        for (int reqId : parallelIds) {
            const ParallelDaemonJob& job = mParallelJobs[reqId];
            const bool isHeavy = (job.lane == QLatin1String("heavy"));
            QString laneLabel = isHeavy ? tr("HEAVY") : tr("FAST");
            QString streamState;
            QString badgeColor = isHeavy ? QStringLiteral("#8e44ad") : QStringLiteral("#2980b9");
            if (job.ownsEditorStream) {
                streamState = tr("LIVE STREAM %1c").arg(job.streamedChars);
                badgeColor = QStringLiteral("#27ae60");
            } else if (job.streamedChars > 0) {
                streamState = tr("BUFFERED %1c").arg(job.streamedChars);
                badgeColor = QStringLiteral("#d68910");
            } else if (!job.stageStatus.isEmpty()) {
                streamState = job.stageStatus.left(28);
            } else {
                streamState = tr("THINKING");
            }
            double elapsedSec = (job.startedAtMs > 0) ? qMax(0.0, (nowMs - job.startedAtMs) / 1000.0) : 0.0;
            QString ttftPart = (job.ttftMs >= 0)
                ? QString(" · TTFT %1s").arg(job.ttftMs / 1000.0, 0, 'f', 1)
                : QString();

            QWidget* rowW = new QWidget;
            rowW->setStyleSheet("QWidget { background-color: #1f2d3a; border: 1px solid #2e86c1; border-radius: 4px; }");
            QHBoxLayout* rl = new QHBoxLayout(rowW);
            rl->setContentsMargins(6, 4, 6, 4);
            rl->setSpacing(6);

            QLabel* badge = new QLabel(QString("%1 · %2 · %3 (%4s%5)")
                .arg(laneLabel, job.mode.toUpper(), streamState).arg(elapsedSec, 0, 'f', 1).arg(ttftPart));
            badge->setStyleSheet(QString("QLabel { background-color: %1; color: white; font-size: 9px; font-weight: bold; padding: 2px 6px; border-radius: 3px; border: none; }").arg(badgeColor));
            rl->addWidget(badge);

            QString preview = job.prompt.simplified();
            if (preview.length() > 80) preview = preview.left(80) + QStringLiteral("...");
            QLabel* txt = new QLabel(preview);
            txt->setToolTip(job.prompt);
            txt->setStyleSheet("QLabel { color: #ecf0f1; font-size: 10px; border: none; }");
            rl->addWidget(txt, 1);

            QPushButton* cancelJobBtn = new QPushButton(tr("Cancel"));
            cancelJobBtn->setStyleSheet("QPushButton { background-color: #922b21; color: white; font-size: 9px; padding: 2px 6px; border-radius: 3px; border: none; }"
                                        "QPushButton:hover { background-color: #c0392b; }");
            connect(cancelJobBtn, &QPushButton::clicked, this, [this, reqId]() {
                cancelParallelJob(reqId);
            });
            rl->addWidget(cancelJobBtn);
            listLayout->addWidget(rowW);
        }

        // 1b. Legacy / validation / error-check single-slot activity
        if (singleInFlight) {
            QString statusText = tr("Running");
            QString badgeColor = QStringLiteral("#2980b9");
            if (mXFallbackInFlight) {
                statusText = tr("Applying Fallback + Syncing State");
                badgeColor = QStringLiteral("#d35400");
            } else if (mValidationBusy) {
                statusText = tr("Validating (Val Server)");
                badgeColor = QStringLiteral("#8e44ad");
            } else if (mXErrorCheckInFlight || mWaitingForErrorCheck) {
                statusText = tr("Checking Main Server");
                badgeColor = QStringLiteral("#16a085");
            } else if (mFullStatusText.contains(QStringLiteral("Jev"), Qt::CaseInsensitive)) {
                statusText = tr("Classifying (Jev)");
                badgeColor = QStringLiteral("#1abc9c");
            } else {
                statusText = tr("Generating");
            }

            QString elapsedStr;
            if (mXActivePromptStartMs > 0) {
                double sec = qMax(0.0, (nowMs - mXActivePromptStartMs) / 1000.0);
                elapsedStr = QString(" (%1s)").arg(sec, 0, 'f', 1);
            }

            QWidget* rowW = new QWidget;
            rowW->setStyleSheet("QWidget { background-color: #1f2d3a; border: 1px solid #2e86c1; border-radius: 4px; }");
            QHBoxLayout* rl = new QHBoxLayout(rowW);
            rl->setContentsMargins(6, 4, 6, 4);
            rl->setSpacing(6);

            QLabel* badge = new QLabel(QString("ACTIVE · %1%2").arg(statusText, elapsedStr));
            badge->setStyleSheet(QString("QLabel { background-color: %1; color: white; font-size: 9px; font-weight: bold; padding: 2px 6px; border-radius: 3px; border: none; }").arg(badgeColor));
            rl->addWidget(badge);

            QString activePrompt = !mXCurrentPrompt.trimmed().isEmpty() ? mXCurrentPrompt.trimmed() : mFullStatusText;
            QString preview = activePrompt.simplified();
            if (preview.length() > 90) preview = preview.left(90) + QStringLiteral("...");
            QLabel* txt = new QLabel(preview);
            txt->setToolTip(activePrompt);
            txt->setStyleSheet("QLabel { color: #ecf0f1; font-size: 10px; border: none; }");
            rl->addWidget(txt, 1);

            QPushButton* cancelActiveBtn = new QPushButton(tr("Cancel Active"));
            cancelActiveBtn->setStyleSheet("QPushButton { background-color: #922b21; color: white; font-size: 9px; padding: 2px 6px; border-radius: 3px; border: none; }"
                                           "QPushButton:hover { background-color: #c0392b; }");
            connect(cancelActiveBtn, &QPushButton::clicked, this, [this]() {
                cancelActivePromptOnly();
            });
            rl->addWidget(cancelActiveBtn);
            listLayout->addWidget(rowW);
        }

        // 2. Queued X-Append jobs
        for (int i = 0; i < mXAppendQueue.size(); ++i) {
            const XAppendJob& job = mXAppendQueue.at(i);
            QWidget* rowW = new QWidget;
            rowW->setStyleSheet("QWidget { background-color: #262626; border: 1px solid #3c3c3c; border-radius: 4px; }");
            QHBoxLayout* rl = new QHBoxLayout(rowW);
            rl->setContentsMargins(6, 4, 6, 4);
            rl->setSpacing(6);

            QString modeLabel = job.autoSwitch ? tr("AUTO") : job.mode.toUpper();
            if (job.kind == XJobKind::ValidationRag) modeLabel += QStringLiteral(" RAG");
            double waitSec = (job.enqueuedAtMs > 0) ? qMax(0.0, (nowMs - job.enqueuedAtMs) / 1000.0) : 0.0;
            QLabel* badge = new QLabel(QString("#%1 · %2 · %3s").arg(i + 1).arg(modeLabel).arg(waitSec, 0, 'f', 0));
            badge->setStyleSheet("QLabel { background-color: #34495e; color: #d5dbdb; font-size: 9px; font-weight: bold; padding: 2px 6px; border-radius: 3px; border: none; }");
            rl->addWidget(badge);

            QString preview = job.prompt.simplified();
            if (preview.length() > 90) preview = preview.left(90) + QStringLiteral("...");
            QLabel* txt = new QLabel(preview);
            txt->setToolTip(job.prompt);
            txt->setStyleSheet("QLabel { color: #dddddd; font-size: 10px; border: none; }");
            rl->addWidget(txt, 1);

            QPushButton* rmBtn = new QPushButton(QString::fromUtf8("\xE2\x9C\x96"));
            rmBtn->setToolTip(tr("Remove this prompt from the queue"));
            rmBtn->setFixedWidth(24);
            rmBtn->setStyleSheet("QPushButton { background-color: #641e16; color: #f5b7b1; font-size: 9px; font-weight: bold; padding: 2px; border-radius: 3px; border: none; }"
                                 "QPushButton:hover { background-color: #c0392b; color: white; }");
            connect(rmBtn, &QPushButton::clicked, this, [this, i]() {
                if (i >= 0 && i < mXAppendQueue.size()) {
                    QString removedPrompt = mXAppendQueue.at(i).prompt.left(80);
                    mXAppendQueue.removeAt(i);
                    if (mXAutoAppendLog) {
                        mXAutoAppendLog->append(QString("<span style='color:#e67e22;'>[QUEUE]</span> Cancelled queued prompt: <span style='color:#aaa;'>%1</span>")
                            .arg(removedPrompt.toHtmlEscaped()));
                    }
                    updateCancelButtonState();
                }
            });
            rl->addWidget(rmBtn);
            listLayout->addWidget(rowW);
        }

        // 3. Queued classic Append jobs
        for (int i = 0; i < mAppendQueue.size(); ++i) {
            const QString& p = mAppendQueue.at(i);
            QWidget* rowW = new QWidget;
            rowW->setStyleSheet("QWidget { background-color: #262626; border: 1px solid #3c3c3c; border-radius: 4px; }");
            QHBoxLayout* rl = new QHBoxLayout(rowW);
            rl->setContentsMargins(6, 4, 6, 4);
            rl->setSpacing(6);

            QLabel* badge = new QLabel(QString("APPEND #%1").arg(i + 1));
            badge->setStyleSheet("QLabel { background-color: #2c3e50; color: #aed6f1; font-size: 9px; font-weight: bold; padding: 2px 6px; border-radius: 3px; border: none; }");
            rl->addWidget(badge);

            QString preview = p.simplified();
            if (preview.length() > 90) preview = preview.left(90) + QStringLiteral("...");
            QLabel* txt = new QLabel(preview);
            txt->setToolTip(p);
            txt->setStyleSheet("QLabel { color: #dddddd; font-size: 10px; border: none; }");
            rl->addWidget(txt, 1);

            QPushButton* rmBtn = new QPushButton(QString::fromUtf8("\xE2\x9C\x96"));
            rmBtn->setToolTip(tr("Remove this Append prompt from the queue"));
            rmBtn->setFixedWidth(24);
            rmBtn->setStyleSheet("QPushButton { background-color: #641e16; color: #f5b7b1; font-size: 9px; font-weight: bold; padding: 2px; border-radius: 3px; border: none; }"
                                 "QPushButton:hover { background-color: #c0392b; color: white; }");
            connect(rmBtn, &QPushButton::clicked, this, [this, i]() {
                if (i >= 0 && i < mAppendQueue.size()) {
                    mAppendQueue.removeAt(i);
                    updateCancelButtonState();
                }
            });
            rl->addWidget(rmBtn);
            listLayout->addWidget(rowW);
        }

        if (!inFlight && totalQueued == 0) {
            QLabel* emptyLbl = new QLabel(tr("No active or queued prompts."));
            emptyLbl->setAlignment(Qt::AlignCenter);
            emptyLbl->setStyleSheet("QLabel { color: #7f8c8d; font-style: italic; padding: 20px; }");
            listLayout->addWidget(emptyLbl);
        }
        listLayout->addStretch();
    };

    connect(clearQueuedBtn, &QPushButton::clicked, this, [this, &rebuildList]() {
        const int dropped = mXAppendQueue.size() + mAppendQueue.size();
        mXAppendQueue.clear();
        mAppendQueue.clear();
        if (dropped > 0 && mXAutoAppendLog) {
            mXAutoAppendLog->append(QString("<span style='color:#e67e22;'>[QUEUE]</span> Cleared %1 queued prompt(s) (active prompt continues).").arg(dropped));
        }
        updateCancelButtonState();
        rebuildList();
    });
    connect(cancelAllBtn, &QPushButton::clicked, this, [this, &rebuildList]() {
        onCancelClicked();
        rebuildList();
    });
    connect(closeBtn, &QPushButton::clicked, &dlg, &QDialog::accept);

    rebuildList();
    QTimer refreshTimer(&dlg);
    refreshTimer.setInterval(500);
    connect(&refreshTimer, &QTimer::timeout, &dlg, rebuildList);
    refreshTimer.start();

    dlg.exec();
}

void AiAssistWidget::onCancelClicked() {
    const bool hasActiveWork = mDaemonBusy
        || !mParallelJobs.isEmpty()
        || (mCurrentProcess != nullptr)
        || mValidationBusy
        || mXFallbackInFlight
        || mXErrorCheckInFlight
        || mWaitingForErrorCheck
        || !mAppendQueue.isEmpty()
        || !mXAppendQueue.isEmpty();
    if (!hasActiveWork) {
        setProcessingState(false);
        return;
    }

    // Cancel all active parallel two-lane jobs first
    const QList<int> parallelReqIds = mParallelJobs.keys();
    mParallelJobs.clear();
    mHeavyLaneReqId = 0;
    mFastLaneReqId = 0;
    mActiveEditorStreamReqId = 0;
    if (mDaemonProcess && mDaemonReady) {
        for (int pid : parallelReqIds) {
            QJsonObject cancelCmd;
            cancelCmd["command"] = QStringLiteral("cancel");
            cancelCmd["request_id"] = pid;
            mDaemonProcess->write(QJsonDocument(cancelCmd).toJson(QJsonDocument::Compact) + "\n");
        }
    }

    const int cancelledReqId = mActiveRequestId;
    mActiveRequestId = 0;
    mCurrentCallback = nullptr;
    mDaemonBusy = false;
    mXFallbackInFlight = false;

    mAppendQueue.clear();
    mXAppendQueue.clear();
    mPendingXCommitQueue.clear();
    mXInstantRagQueue.clear();
    mXInstantRagInFlight = false;
    mPriorityCallbacks.clear();
    mRagVerifyInFlight = false;

    if (mErrorCheckTimer) {
        mErrorCheckTimer->stop();
    }
    mWaitingForErrorCheck = false;
    mXErrorCheckInFlight = false;
    mXLastInsertedChunk.clear();
    mRagFallbackCode.clear();
    mPendingFallbackMode.clear();

    clearActiveStreamPreview();

    if (mValidationBusy) {
        mValidationBusy = false;
        mValidationCallback = nullptr;
        if (mValidationTimeoutTimer) {
            mValidationTimeoutTimer->stop();
        }
        if (mXStreamDoc && mXStreamOuterStart >= 0 && mXStreamOuterLen > 0) {
            QTextDocument* td = mXStreamDoc->textDocument();
            const int maxPos = qMax(0, td->characterCount() - 1);
            const int s = qBound(0, mXStreamOuterStart, maxPos);
            const int e = qBound(s, mXStreamOuterStart + mXStreamOuterLen, maxPos);
            if (e > s) {
                QTextCursor c(td);
                c.setPosition(s);
                c.setPosition(e, QTextCursor::KeepAnchor);
                c.removeSelectedText();
            }
        }
        mXStreamDoc = nullptr;
        mXStreamOuterStart = -1;
        mXStreamBlockStart = -1;
        mXStreamBlockLen = 0;
        mXStreamOuterLen = 0;
        if (mValServerStatusLabel) {
            mValServerStatusLabel->setText(tr("Cancelled"));
            mValServerStatusLabel->setStyleSheet(
                "QLabel { background-color: #2c3e50; color: #f39c12; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        }
    }

    if (mXActivePromptId != 0) {
        finishXPromptTimer(QStringLiteral("#95a5a6"));
    }

    if (mCurrentProcess) {
        QProcess* proc = mCurrentProcess;
        mCurrentProcess = nullptr;
        disconnect(proc, nullptr, this, nullptr);
        proc->kill();
        proc->deleteLater();
    }

    if (mDaemonProcess && mDaemonProcess->state() == QProcess::Running) {
        QJsonObject cancelCmd;
        cancelCmd["command"] = QStringLiteral("cancel");
        if (cancelledReqId != 0) {
            cancelCmd["request_id"] = cancelledReqId;
        }
        mDaemonProcess->write(QJsonDocument(cancelCmd).toJson(QJsonDocument::Compact) + "\n");
    }

    setProcessingState(false);
    mFullStatusText = tr("Cancelled");
    mStatusBtn->setText(mFullStatusText);
    if (mAutoAppendLog) {
        mAutoAppendLog->append(QString("<span style='color:#e67e22;'>[CANCELLED]</span> Prompt cancelled by user."));
    }
    if (mXAutoAppendLog) {
        mXAutoAppendLog->append(QString("<span style='color:#e67e22;'>[CANCELLED]</span> Prompt cancelled by user."));
    }
    qDebug() << "[AiAssist] Prompt cancelled by user, request_id:" << cancelledReqId;
}

void AiAssistWidget::onPerformancePanicResetClicked() {
    // 1. Cancel any active AI prompt & clear pending queues (without stopping daemon, val-server, or STT)
    onCancelClicked();
    clearLiveDictationPreview();

    // 2. Wipe all SuperCollider sound, Ndefs, Pbindefs, Tdefs, Design synths, MIDIdefs, and user env vars
    //    while keeping the audio server booted, MIDI controller preference intact, and PerfMixer safety active.
    const QString resetSc = QStringLiteral(
        "(\n"
        "try { ScPerfMixer.clearDesignSynth } {};\n"
        "try { ScStepSeq.onDesignStopped } {};\n"
        "try { Pdef.removeAll } {};\n"
        "try { Tdef.removeAll } {};\n"
        "try { Ndef.clear(0) } {};\n"
        "try { MIDIdef.freeAll } {};\n"
        "try { Window.closeAll } {};\n"
        "try {\n"
        "    var env = currentEnvironment;\n"
        "    if(env.notNil) {\n"
        "        var keep = IdentitySet[\\scPreferredMidiUid, \\scPreferredMidiLabel, \\scPreferredMidiOmni];\n"
        "        env.keys.copy.do { |k|\n"
        "            if(keep.includes(k).not) {\n"
        "                var v = env[k];\n"
        "                if(v.isKindOf(Bus)) { try { v.free } {} };\n"
        "                if(v.isKindOf(Buffer)) { try { v.free } {} };\n"
        "                if(v.isKindOf(Node)) { try { v.free } {} };\n"
        "                if(v.respondsTo(\\stop)) { try { v.stop } {} };\n"
        "                env[k] = nil;\n"
        "            };\n"
        "        };\n"
        "    };\n"
        "} {};\n"
        "try { s.freeAll } {};\n"
        "try { CmdPeriod.run } {};\n"
        "try { History.clear.start } {};\n"
        "\"[PANIC RESET] SuperCollider audio & environment reset to clean slate (server, MIDI pref, daemon & STT kept active).\".postln;\n"
        ")"
    );
    Main::evaluateCode(resetSc, true);

    // 3. Clear the active editor document (single undoable edit) and its PromptNavBar chips
    Document* doc = Main::instance()->documentManager()->activeDocument();
    if (doc && doc->textDocument()) {
        QTextCursor cursor(doc->textDocument());
        cursor.beginEditBlock();
        cursor.select(QTextCursor::Document);
        cursor.removeSelectedText();
        cursor.endEditBlock();
        if (PromptNavBar* navBar = promptNavBar()) {
            navBar->restoreFromJsonArray(doc, QJsonArray(), true);
        }
    }
    mXLastNavEntryId = 0;
    mXLastNavDoc = nullptr;

    // 4. Reset AI composition state in both IDE and running Python daemon (without restarting daemon or STT)
    mCompositionState.clear();
    if (mDaemonProcess && mDaemonProcess->state() == QProcess::Running) {
        QJsonObject resetCmd;
        resetCmd["command"] = QStringLiteral("reset_composition_state");
        mDaemonProcess->write(QJsonDocument(resetCmd).toJson(QJsonDocument::Compact) + "\n");
    }

    // 5. Reset session block counters & logs while preserving daemon, val-server, STT, preset, and KB settings
    mXDictationBlockIndex = 0;
    mDictationBlockIndex = 0;
    if (mXPrompt) mXPrompt->clear();
    if (mAppendPrompt) mAppendPrompt->clear();
    const QString banner = QStringLiteral(
        "<span style='color:#ff6b6b; font-weight:bold;'>[PANIC RESET]</span> "
        "<span style='color:#ddd;'>Audio, code, and composition state wiped clean. "
        "AI daemon, validation server, and STT remain active.</span>");
    if (mXAutoAppendLog) {
        mXAutoAppendLog->clear();
        mXAutoAppendLog->append(banner);
    }
    if (mAutoAppendLog) {
        mAutoAppendLog->clear();
        mAutoAppendLog->append(banner);
    }

    mFullStatusText = tr("Panic Reset — Clean Slate Ready");
    if (mStatusBtn) mStatusBtn->setText(mFullStatusText);
    updateCancelButtonState();
    qDebug() << "[AiAssist] Performance Panic Reset completed (daemon & STT preserved).";
}

QJsonObject AiAssistWidget::basePayload() const {
    QJsonObject data;
    Document* doc = Main::instance()->documentManager()->activeDocument();
    if (doc) {
        data["active_file"] = doc->filePath();
    }
    data["model"] = currentModelKey();

    const QJsonObject caps = activeModelCapabilities();
    const bool supportsTemp = caps.value("supports_temperature").toBool(true);
    if (supportsTemp && mTempSlider) {
        data["temperature"] = mTempSlider->value() / 10.0;
    } else {
        data["temperature"] = QJsonValue(QJsonValue::Null);
    }

    const QString thinkData = mThinkingCombo ? mThinkingCombo->currentData().toString() : QString();
    int budget = 0;
    if (thinkData.startsWith(QStringLiteral("budget:"))) {
        budget = thinkData.mid(7).toInt();
    }
    data["thinking"] = budget;
    data["thinking_effort"] = thinkData;
    return data;
}

void AiAssistWidget::updateBootLoadingState(const QString& statusDetail) {
    const bool loading = (!mDaemonReady || mDictationLoading);
    if (mBootLoadingBanner) {
        if (loading) {
            QString detail = statusDetail.trimmed();
            if (detail.isEmpty()) {
                detail = !mDaemonReady
                    ? tr("Booting AI daemon & RAG engine...")
                    : tr("Loading STT Whisper model...");
            }
            if (detail.length() > 72)
                detail = detail.left(72) + QStringLiteral("...");
            mBootLoadingBanner->setText(QString::fromUtf8("\xE2\x8F\xB3 ") + detail);
            mBootLoadingBanner->setVisible(true);
        } else {
            mBootLoadingBanner->setVisible(false);
        }
    }

    auto setGrayedOut = [](QWidget* w, bool grayed) {
        if (!w) return;
        w->setEnabled(!grayed);
        if (grayed) {
            QGraphicsOpacityEffect* eff = qobject_cast<QGraphicsOpacityEffect*>(w->graphicsEffect());
            if (!eff) {
                eff = new QGraphicsOpacityEffect(w);
                w->setGraphicsEffect(eff);
            }
            eff->setOpacity(0.42);
        } else if (w->graphicsEffect()) {
            w->setGraphicsEffect(nullptr);
        }
    };

    setGrayedOut(mTopControlsWidget, loading);

    if (mTabWidget) {
        // Keep the tab widget itself enabled so the Post window tab remains accessible while loading
        mTabWidget->setEnabled(true);
        if (mTabWidget->graphicsEffect()) {
            mTabWidget->setGraphicsEffect(nullptr);
        }
        for (int i = 0; i < mTabWidget->count(); ++i) {
            QWidget* page = mTabWidget->widget(i);
            const bool isPost = (page == mPostWindow);
            if (isPost) {
                mTabWidget->setTabEnabled(i, true);
                setGrayedOut(page, false);
            } else {
                mTabWidget->setTabEnabled(i, !loading);
                setGrayedOut(page, loading);
            }
        }
    }
}

void AiAssistWidget::renderLiveDictationPreview() {
    if (!mLiveDictationActive || !mLiveDictationEditor || mLiveDictationAnchorPos < 0)
        return;

    QPlainTextEdit* ed = mLiveDictationEditor.data();
    QTextDocument* doc = ed->document();
    const int docLen = qMax(0, doc->characterCount() - 1);
    const int anchor = qBound(0, mLiveDictationAnchorPos, docLen);

    const bool isCross = (ed == mXPrompt);
    const int nextBlockNum = (isCross ? mXDictationBlockIndex : mDictationBlockIndex) + 1;

    QString preview;
    if (anchor > 0) {
        preview += QString("\n%1) \u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\n").arg(nextBlockNum);
    }
    preview += mLiveDictationDisplayedText;
    preview += mLiveDictationFinalizing ? QString::fromUtf8(" \xE2\x80\xA6") : QString::fromUtf8(" \xE2\x96\x8C");

    QTextCursor cursor(doc);
    cursor.setPosition(anchor);
    cursor.movePosition(QTextCursor::End, QTextCursor::KeepAnchor);
    cursor.insertText(preview);

    QTextCursor viewCur = ed->textCursor();
    viewCur.movePosition(QTextCursor::End);
    ed->setTextCursor(viewCur);
    ed->ensureCursorVisible();
}

void AiAssistWidget::advanceLiveDictationReveal() {
    if (!mLiveDictationActive) {
        if (mLiveDictationRevealTimer)
            mLiveDictationRevealTimer->stop();
        return;
    }

    if (mLiveDictationDisplayedText == mLiveDictationTargetText) {
        if (mLiveDictationRevealTimer)
            mLiveDictationRevealTimer->stop();
        return;
    }

    const int curLen = mLiveDictationDisplayedText.length();
    const int tgtLen = mLiveDictationTargetText.length();
    if (curLen < tgtLen && mLiveDictationTargetText.startsWith(mLiveDictationDisplayedText)) {
        const int remaining = tgtLen - curLen;
        const int step = qMax(1, remaining / 5);
        mLiveDictationDisplayedText = mLiveDictationTargetText.left(qMin(tgtLen, curLen + step));
    } else {
        mLiveDictationDisplayedText = mLiveDictationTargetText;
    }

    renderLiveDictationPreview();

    if (mLiveDictationDisplayedText == mLiveDictationTargetText && mLiveDictationRevealTimer) {
        mLiveDictationRevealTimer->stop();
    }
}

void AiAssistWidget::updateLiveDictationPartial(const QString& partialText) {
    const QString cleaned = partialText.trimmed();
    if (cleaned.isEmpty())
        return;

    const bool isCrossAppend = mDictating
        ? mDictationTargetIsXAppend
        : (mTabWidget && mTabWidget->tabText(mTabWidget->currentIndex()) == tr("X-Append"));
    QPlainTextEdit* target = isCrossAppend ? mXPrompt : mAppendPrompt;
    if (!target)
        return;

    if (!mLiveDictationActive || mLiveDictationEditor != target) {
        if (mLiveDictationActive && mLiveDictationEditor && mLiveDictationEditor != target) {
            clearLiveDictationPreview();
        }
        mLiveDictationEditor = target;
        mLiveDictationAnchorPos = target->toPlainText().length();
        mLiveDictationActive = true;
        mLiveDictationFinalizing = false;
        mLiveDictationDisplayedText.clear();
    }

    mLiveDictationFinalizing = false;
    mLiveDictationTargetText = cleaned;

    // Keep the shared prefix if Whisper revised earlier words, then stream forward smoothly.
    int prefixLen = 0;
    const int minLen = qMin(mLiveDictationDisplayedText.length(), mLiveDictationTargetText.length());
    while (prefixLen < minLen && mLiveDictationDisplayedText.at(prefixLen) == mLiveDictationTargetText.at(prefixLen)) {
        ++prefixLen;
    }
    if (prefixLen < mLiveDictationDisplayedText.length()) {
        mLiveDictationDisplayedText = mLiveDictationDisplayedText.left(prefixLen);
    }

    if (!mLiveDictationRevealTimer) {
        mLiveDictationRevealTimer = new QTimer(this);
        mLiveDictationRevealTimer->setInterval(18);
        connect(mLiveDictationRevealTimer, &QTimer::timeout, this, &AiAssistWidget::advanceLiveDictationReveal);
    }

    advanceLiveDictationReveal();
    if (mLiveDictationDisplayedText != mLiveDictationTargetText && !mLiveDictationRevealTimer->isActive()) {
        mLiveDictationRevealTimer->start();
    }
}

void AiAssistWidget::commitLiveDictationFinal(QPlainTextEdit* target, int blockIdx, const QString& finalText) {
    if (mLiveDictationRevealTimer)
        mLiveDictationRevealTimer->stop();

    if (!target) {
        mLiveDictationActive = false;
        mLiveDictationFinalizing = false;
        mLiveDictationAnchorPos = -1;
        mLiveDictationDisplayedText.clear();
        mLiveDictationTargetText.clear();
        mLiveDictationEditor.clear();
        return;
    }

    if (mLiveDictationActive && mLiveDictationEditor == target && mLiveDictationAnchorPos >= 0) {
        QTextDocument* doc = target->document();
        const int docLen = qMax(0, doc->characterCount() - 1);
        const int anchor = qBound(0, mLiveDictationAnchorPos, docLen);

        QString committed;
        if (anchor > 0) {
            committed += QString("\n%1) \u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\n").arg(blockIdx);
        }
        committed += finalText;

        QTextCursor cursor(doc);
        cursor.setPosition(anchor);
        cursor.movePosition(QTextCursor::End, QTextCursor::KeepAnchor);
        cursor.insertText(committed);
    } else {
        if (mLiveDictationActive && mLiveDictationEditor && mLiveDictationEditor != target) {
            clearLiveDictationPreview();
        }
        QString current = target->toPlainText();
        if (!current.isEmpty())
            current += QString("\n%1) \u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\n").arg(blockIdx);
        current += finalText;
        target->setPlainText(current);
    }

    mLiveDictationActive = false;
    mLiveDictationFinalizing = false;
    mLiveDictationAnchorPos = -1;
    mLiveDictationDisplayedText.clear();
    mLiveDictationTargetText.clear();
    mLiveDictationEditor.clear();

    QTextCursor viewCur = target->textCursor();
    viewCur.movePosition(QTextCursor::End);
    target->setTextCursor(viewCur);
    target->ensureCursorVisible();
}

void AiAssistWidget::clearLiveDictationPreview() {
    if (mLiveDictationRevealTimer)
        mLiveDictationRevealTimer->stop();

    if (mLiveDictationActive && mLiveDictationEditor && mLiveDictationAnchorPos >= 0) {
        QTextDocument* doc = mLiveDictationEditor->document();
        const int docLen = qMax(0, doc->characterCount() - 1);
        const int anchor = qBound(0, mLiveDictationAnchorPos, docLen);
        QTextCursor cursor(doc);
        cursor.setPosition(anchor);
        cursor.movePosition(QTextCursor::End, QTextCursor::KeepAnchor);
        cursor.removeSelectedText();
    }

    mLiveDictationActive = false;
    mLiveDictationFinalizing = false;
    mLiveDictationAnchorPos = -1;
    mLiveDictationDisplayedText.clear();
    mLiveDictationTargetText.clear();
    mLiveDictationEditor.clear();
}

void AiAssistWidget::startDaemon() {
    if (mDaemonProcess) return;

    mDaemonProcess = new QProcess(this);
    mDaemonOutputBuffer.clear();
    mDaemonReady = false;
    mDaemonBusy = false;
    mDictationLoading = false;
    clearLiveDictationPreview();
    updateBootLoadingState(tr("Starting AI daemon..."));

    QString scriptPath = backendScriptPath();
    mDaemonProcess->setWorkingDirectory(QFileInfo(scriptPath).absolutePath());

    connect(mDaemonProcess, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, &AiAssistWidget::onDaemonFinished);

    connect(mDaemonProcess, &QProcess::readyReadStandardError, this, [this]() {
        if (!mDaemonProcess) return;
        
        // ALWAYS read the buffer to prevent IPC pipe deadlock!
        // If we don't read it, the OS pipe buffer fills up and Python's print() calls block forever.
        QByteArray err = mDaemonProcess->readAllStandardError();
        
        // Skip updating the UI status text while an API call is in progress
        // (prevents RealtimeSTT prints like "speak now" from overwriting
        //  the "Processing..." or result status text)
        if (mDaemonBusy) return;
        QString text = QString::fromUtf8(err).trimmed();
        if (!text.isEmpty()) {
            QStringList lines = text.split('\n', Qt::SkipEmptyParts);
            if (!lines.isEmpty()) {
                QString statusText = lines.last().trimmed();
                if (statusText.length() > 60) {
                    statusText = statusText.left(60) + "...";
                }
                QString truncated = statusText.left(30);
                if (statusText.length() > 30) truncated += "...";
                mFullStatusText = statusText;
                mStatusBtn->setText(truncated);
                if (!mDaemonReady || mDictationLoading) {
                    updateBootLoadingState(statusText);
                }
            }
        }
    });

    connect(mDaemonProcess, &QProcess::readyReadStandardOutput, this, [this]() {
        if (!mDaemonProcess) return;
        mDaemonOutputBuffer.append(mDaemonProcess->readAllStandardOutput());
        
        // Process newline-delimited JSON
        int newlineIdx;
        while ((newlineIdx = mDaemonOutputBuffer.indexOf('\n')) != -1) {
            QByteArray line = mDaemonOutputBuffer.left(newlineIdx);
            mDaemonOutputBuffer.remove(0, newlineIdx + 1);
            if (!line.trimmed().isEmpty()) {
                handleDaemonResponse(line);
            }
        }
    });

    mFullStatusText = tr("Starting AI daemon...");
    mStatusBtn->setText(mFullStatusText);
    updateBootLoadingState(mFullStatusText);
    
    QStringList args;
    args << scriptPath << "serve";
    qDebug() << "[AutoAppend] Starting daemon:" << pythonPath() << args;
    mDaemonProcess->start(pythonPath(), args);
    qDebug() << "[AutoAppend] Daemon process started, pid:" << mDaemonProcess->processId();
}

void AiAssistWidget::onDaemonFinished(int exitCode, QProcess::ExitStatus exitStatus) {
    // Capture any remaining stderr before the process is destroyed
    QString lastStderr;
    if (mDaemonProcess) {
        lastStderr = QString::fromUtf8(mDaemonProcess->readAllStandardError()).trimmed();
    }

    mDaemonReady = false;
    mDaemonBusy = false;
    mDictationLoading = false;
    clearLiveDictationPreview();
    updateBootLoadingState(tr("AI daemon stopped unexpectedly."));
    mActiveRequestId = 0;
    mCurrentCallback = nullptr;
    mAppendQueue.clear();
    mXAppendQueue.clear();
    mPendingXCommitQueue.clear();
    mXInstantRagQueue.clear();
    mXInstantRagInFlight = false;
    mPriorityCallbacks.clear();
    mRagVerifyInFlight = false;
    mWaitingForErrorCheck = false;
    mXErrorCheckInFlight = false;
    if (mErrorCheckTimer) mErrorCheckTimer->stop();
    if (mXActivePromptId != 0) finishXPromptTimer(QStringLiteral("#e74c3c"));
    setProcessingState(false);

    // Reset dictation state if it was active
    if (mDictating) {
        mDictating = false;
        mDictateBtn->setChecked(false);
        mDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
    }

    // Dismiss dictation loading dialog if it's open
    if (mDictationLoadingDialog) {
        mDictationLoadingDialog->accept();
        mDictationLoadingDialog->deleteLater();
        mDictationLoadingDialog = nullptr;
    }

    mDaemonProcess->deleteLater();
    mDaemonProcess = nullptr;

    QString crashInfo = exitStatus == QProcess::CrashExit
        ? tr("AI daemon CRASHED (signal/segfault)")
        : tr("AI daemon exited with code %1").arg(exitCode);

    if (!lastStderr.isEmpty()) {
        // Show last 500 chars of stderr to help diagnose
        QString stderrTail = lastStderr.right(500);
        crashInfo += tr("\n\nLast stderr:\n%1").arg(stderrTail);
    }

    qDebug() << "[AutoAppend] DAEMON DIED:" << crashInfo;
    mAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[DAEMON CRASH]</span> %1")
        .arg(crashInfo.left(200).toHtmlEscaped()));

    mFullStatusText = tr("AI daemon stopped unexpectedly.");
    mStatusBtn->setText(mFullStatusText);

    // Show detailed error to user
    QMessageBox::critical(this, tr("AI Daemon Crashed"), crashInfo);
}

void AiAssistWidget::handleDaemonResponse(const QByteArray& jsonLine) {
    QJsonDocument doc = QJsonDocument::fromJson(jsonLine);
    if (doc.isNull() || !doc.isObject()) {
        // If we were waiting for a response and got garbled JSON, recover
        if (mDaemonBusy) {
            qWarning() << "AiAssist: garbled daemon response while busy, resetting state:" << jsonLine.left(200);
            mDaemonBusy = false;
            mActiveRequestId = 0;
            mCurrentCallback = nullptr;
            if (mXActivePromptId != 0) {
                finishXPromptTimer(QStringLiteral("#e74c3c"));
            }
            setProcessingState(false);
            processAppendQueue();
            processXAppendQueue();
            processRagVerifyQueue();
        }
        return;
    }
    QJsonObject result = doc.object();

    // --- Daemon ready handshake ---
    if (!mDaemonReady && result.contains("status") && result["status"].toString() == "ready") {
        mDaemonReady = true;
        mFullStatusText = tr("AI daemon ready.");
        mStatusBtn->setText(mFullStatusText);
        updateBootLoadingState();
        qDebug() << "[AutoAppend] Daemon READY, pid:" << (mDaemonProcess ? mDaemonProcess->processId() : 0);
        refreshAudioInputDevices();
        processAppendQueue();
        processXAppendQueue();
        return;
    }

    // --- Voice dictation streaming messages ---
    if (result.contains("type")) {
        QString type = result["type"].toString();

        if (type == "audio_inputs_list") {
            populateMicCombos(result);
            return;
        }

        if (type == "dictation_final") {
            QString block = result["text"].toString();
            if (block.trimmed().isEmpty()) return;
            mLastDictationBlock = block;
            
            bool isCrossAppend = mDictating
                ? mDictationTargetIsXAppend
                : (mTabWidget && mTabWidget->tabText(mTabWidget->currentIndex()) == tr("X-Append"));
            
            if (isCrossAppend) {
                ++mXDictationBlockIndex;
                qDebug() << "[CrossAppend] dictation_final received, block #" << mXDictationBlockIndex << ", text:" << block.left(80);

                commitLiveDictationFinal(mXPrompt, mXDictationBlockIndex, block);

                const bool autoSwitch = (mXAutoSwitchCheck && mXAutoSwitchCheck->isChecked());
                mXAutoAppendLog->append(QString("<span style='color:#5dade2;'>[Block #%1] Enqueued%2:</span> <span style='color:#ddd;'>%3</span>")
                    .arg(mXDictationBlockIndex)
                    .arg(autoSwitch ? QStringLiteral(" (Auto Switch)") : QString())
                    .arg(block.left(100).toHtmlEscaped()));

                const QString mode = currentXAppendMode();
                // Coalesce consecutive pending dictation utterances while an LLM turn is in flight
                // so extended 20-minute stream-of-consciousness stays in sync instead of building multi-minute lag.
                bool coalesced = false;
                if (!mXAppendQueue.isEmpty()) {
                    XAppendJob& tail = mXAppendQueue.last();
                    if (tail.kind == XJobKind::Dictation
                        && tail.autoSwitch == autoSwitch
                        && (autoSwitch || tail.mode == mode)
                        && (tail.prompt.size() + block.size() <= 600 || mXAppendQueue.size() >= 3)) {
                        if (tail.prompt.size() < 1200) {
                            tail.prompt += QStringLiteral("\n") + block;
                        } else {
                            tail.prompt = tail.prompt.right(800) + QStringLiteral("\n") + block;
                        }
                        tail.enqueuedAtMs = QDateTime::currentMSecsSinceEpoch();
                        coalesced = true;
                    }
                }
                if (!block.trimmed().isEmpty()) {
                    mXLastSentPrompt = block.trimmed();
                }
                if (!coalesced) {
                    mXAppendQueue.enqueue({ block, mode, XJobKind::Dictation, QDateTime::currentMSecsSinceEpoch(), autoSwitch });
                }
                qDebug() << "[CrossAppend]" << (coalesced ? "Coalesced" : "Enqueued")
                         << "block #" << mXDictationBlockIndex
                         << "| autoSwitch:" << autoSwitch
                         << "| queue size:" << mXAppendQueue.size();
                updateCancelButtonState();
                processXAppendQueue(true);
            } else {
                ++mDictationBlockIndex;
                qDebug() << "[AutoAppend] dictation_final received, block #" << mDictationBlockIndex << ", text:" << block.left(80);

                commitLiveDictationFinal(mAppendPrompt, mDictationBlockIndex, block);

                if (mAutoAppendCheck->isChecked()) {
                    mAutoAppendLog->append(QString("<span style='color:#5dade2;'>[Block #%1] Enqueued:</span> <span style='color:#ddd;'>%2</span>")
                        .arg(mDictationBlockIndex).arg(block.left(100).toHtmlEscaped()));
                    mAppendQueue.enqueue(block);
                    qDebug() << "[AutoAppend] Enqueued block #" << mDictationBlockIndex << ", queue size:" << mAppendQueue.size();
                    processAppendQueue();
                }
            }
        }
        
        if (type == "dictation_partial") {
            QString partialText = result["text"].toString();
            if (partialText.trimmed().isEmpty()) return;

            updateLiveDictationPartial(partialText);

            QString truncated = partialText;
            if (truncated.length() > 50)
                truncated = truncated.left(50) + "...";
            mFullStatusText = QString::fromUtf8("\xF0\x9F\x97\xA3 ") + truncated; // 🗣
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet(
                "QPushButton { color: #5dade2; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
            return;
        }

        if (type == "dictation_loading") {
            mDictationLoading = true;
            const QString model = result["model"].toString();
            const QString lang = result["language"].toString();
            const QString loadMsg = model.isEmpty()
                ? tr("Loading STT Whisper model...")
                : tr("Loading STT (%1%2)...").arg(model, lang.isEmpty() ? QString() : QString(" / %1").arg(lang));
            mFullStatusText = loadMsg;
            mStatusBtn->setText(loadMsg);
            mStatusBtn->setStyleSheet("QPushButton { color: #f39c12; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
            updateBootLoadingState(loadMsg);
            return;
        }

        if (type == "dictation_started" || type == "dictation_listening") {
            mDictationModelLoaded = true;
            mDictationLoading = false;
            updateBootLoadingState();
            if (type == "dictation_started" && result.contains("mic_name")) {
                const QString micName = result["mic_name"].toString();
                const int micIdx = result["mic_index"].toInt(-1);
                const QString micMode = result["mic_mode"].toString();
                const QString model = result["model"].toString();
                const QString lang = result["language"].toString();
                const QString nrMode = result["noise_reduction"].toString(QStringLiteral("concert"));
                const QString nrBackend = result["noise_reduction_backend"].toString();
                const QString nrStr = nrBackend.isEmpty() ? nrMode : QString("%1/%2").arg(nrMode, nrBackend);
                const QString msgHtml = QString("<span style='color:#5dade2;'>[STT ACTIVE]</span> Mic: <b>%1</b> (idx=%2, %3) | Model: %4 | Lang: %5 | NR: <b>%6</b>")
                    .arg(micName.toHtmlEscaped())
                    .arg(micIdx)
                    .arg(micMode.toHtmlEscaped(), model.toHtmlEscaped(), (lang.isEmpty() ? QStringLiteral("auto") : lang).toHtmlEscaped(), nrStr.toHtmlEscaped());
                if (mXAutoAppendLog) mXAutoAppendLog->append(msgHtml);
                if (mAutoAppendLog) mAutoAppendLog->append(msgHtml);
            }
            if (mDictationMuted) {
                mFullStatusText = tr("Dictation muted");
                mStatusBtn->setText(mFullStatusText);
                mStatusBtn->setStyleSheet("QPushButton { color: #f39c12; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
            } else {
                mFullStatusText = tr("Listening...");
                mStatusBtn->setText(mFullStatusText);
                mStatusBtn->setStyleSheet("QPushButton { color: #ff4444; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
            }
            if (mDictationLoadingDialog) {
                mDictationLoadingDialog->accept();
                mDictationLoadingDialog->deleteLater();
                mDictationLoadingDialog = nullptr;
            }
            return;
        }

        if (type == "dictation_muted") {
            const bool muted = result.value("muted").toBool(mDictationMuted);
            mDictationMuted = muted;
            if (mDictateMuteBtn && mDictateMuteBtn->isChecked() != muted) {
                QSignalBlocker b(mDictateMuteBtn);
                mDictateMuteBtn->setChecked(muted);
            }
            if (mXDictateMuteBtn && mXDictateMuteBtn->isChecked() != muted) {
                QSignalBlocker b(mXDictateMuteBtn);
                mXDictateMuteBtn->setChecked(muted);
            }
            if (mDictating) {
                if (muted) {
                    mFullStatusText = tr("Dictation muted");
                    mStatusBtn->setText(mFullStatusText);
                    mStatusBtn->setStyleSheet("QPushButton { color: #f39c12; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
                } else {
                    mFullStatusText = tr("Listening...");
                    mStatusBtn->setText(mFullStatusText);
                    mStatusBtn->setStyleSheet("QPushButton { color: #ff4444; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
                }
            }
            return;
        }

        if (type == "dictation_preview_clear") {
            clearLiveDictationPreview();
            return;
        }

        if (type == "dictation_transcribing") {
            if (mLiveDictationActive) {
                if (mLiveDictationRevealTimer)
                    mLiveDictationRevealTimer->stop();
                mLiveDictationDisplayedText = mLiveDictationTargetText;
                mLiveDictationFinalizing = true;
                renderLiveDictationPreview();
            }
            mFullStatusText = tr("Transcribing...");
            mStatusBtn->setText(mFullStatusText);
            // Change color to an orange/yellow to indicate transcription
            mStatusBtn->setStyleSheet("QPushButton { color: #f39c12; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
            return;
        }

        auto resetDictationUi = [this]() {
            mDictating = false;
            mDictationMuted = false;
            mDictationLoading = false;
            clearLiveDictationPreview();
            updateBootLoadingState();
            mDictateBtn->setChecked(false);
            mDictateMuteBtn->setChecked(false);
            mDictLangCombo->setEnabled(true);
            mDictModelCombo->setEnabled(true);
            if (mDictMicCombo) mDictMicCombo->setEnabled(true);
            if (mDictMicRefreshBtn) mDictMicRefreshBtn->setEnabled(true);
            if (mXDictateBtn) mXDictateBtn->setChecked(false);
            if (mXDictateMuteBtn) mXDictateMuteBtn->setChecked(false);
            if (mXDictLangCombo) mXDictLangCombo->setEnabled(true);
            if (mXDictModelCombo) mXDictModelCombo->setEnabled(true);
            if (mXDictMicCombo) mXDictMicCombo->setEnabled(true);
            if (mXDictMicRefreshBtn) mXDictMicRefreshBtn->setEnabled(true);
            if (mDictationLoadingDialog) {
                mDictationLoadingDialog->accept();
                mDictationLoadingDialog->deleteLater();
                mDictationLoadingDialog = nullptr;
            }
        };

        if (type == "dictation_stopped") {
            resetDictationUi();
            mFullStatusText = tr("Dictation stopped.");
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet("QPushButton { color: #aaa; font-size: 10px; padding: 0px 4px; border: none; }");
            return;
        }

        if (type == "dictation_error") {
            resetDictationUi();
            mFullStatusText = tr("Dictation error.");
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet("QPushButton { color: #e74c3c; font-size: 10px; padding: 0px 4px; border: none; }");
            QString errMsg = result["error"].toString();
            mAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[DICTATION ERROR]</span> %1").arg(errMsg.left(200).toHtmlEscaped()));
            if (mXAutoAppendLog)
                mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[DICTATION ERROR]</span> %1").arg(errMsg.left(200).toHtmlEscaped()));
            QMessageBox::critical(this, tr("Dictation Error"),
                                  tr("Failed to start dictation:\n\n%1").arg(errMsg));
            return;
        }
        
        if (type == "debug") {
            qDebug() << "[Dictation Debug]" << result["msg"].toString();
            return;
        }

        if (type == "stream_delta") {
            const QString targetStr = result["target"].toString();
            const int reqId = result.value("request_id").toInt(0);
            const QString delta = result["delta"].toString();
            if (reqId != 0 && mParallelJobs.contains(reqId)) {
                handleParallelStreamDelta(targetStr, reqId, delta);
            } else {
                appendStreamDelta(targetStr, reqId, delta);
            }
            return;
        }

        if (type == "stage_progress") {
            const int reqId = result.value("request_id").toInt(0);
            const QString stage = result["stage"].toString();
            const QString msg = result["message"].toString();
            if (reqId != 0 && mParallelJobs.contains(reqId)) {
                if (!msg.isEmpty()) {
                    mParallelJobs[reqId].stageStatus = msg;
                    updateParallelStatusText();
                }
                if (mXAutoAppendLog && !msg.isEmpty()) {
                    if (stage == QLatin1String("plan_done")) {
                        mXAutoAppendLog->append(
                            QString("<span style='color:#3498db;'>[STAGE 1/2 &#10004;]</span> %1")
                                .arg(msg.toHtmlEscaped()));
                    } else if (stage == QLatin1String("plan_error")) {
                        mXAutoAppendLog->append(
                            QString("<span style='color:#e74c3c;'>[STAGE 1/2 &#10006;]</span> %1")
                                .arg(msg.toHtmlEscaped()));
                    }
                }
                return;
            }
            if (mActiveRequestId != 0 && reqId != 0 && reqId != mActiveRequestId)
                return;
            if (!msg.isEmpty()) {
                mFullStatusText = msg;
                if (mStatusBtn) {
                    mStatusBtn->setText(msg.length() > 45 ? (msg.left(45) + QStringLiteral("...")) : msg);
                }
                if (mXAutoAppendLog) {
                    if (stage == QLatin1String("plan_done")) {
                        mXAutoAppendLog->append(
                            QString("<span style='color:#3498db;'>[STAGE 1/2 &#10004;]</span> %1")
                                .arg(msg.toHtmlEscaped()));
                    } else if (stage == QLatin1String("plan_error")) {
                        mXAutoAppendLog->append(
                            QString("<span style='color:#e74c3c;'>[STAGE 1/2 &#10006;]</span> %1")
                                .arg(msg.toHtmlEscaped()));
                    }
                }
            }
            return;
        }

        if (type == "command_cancelled") {
            qDebug() << "[AiAssist] Daemon acknowledged cancellation for request_id:"
                     << result.value("request_id").toInt();
            return;
        }

        // Catch-all for any other streaming messages to ensure they don't fall through
        // and prematurely trigger the command callback with a partial payload.
        return;
    }
    if (result.contains("composition_state")) {
        mCompositionState = result["composition_state"].toString();
    }

    // --- Skip unsolicited dictation / fire-and-forget command responses ---
    // start_dictation/stop_dictation/reset_composition_state are sent via raw mDaemonProcess->write()
    // without a request_id, whereas every runBackendCommand sets an integer request_id > 0.
    if (result.value("request_id").toInt(0) == 0 && result.contains("status")
        && !result.contains("error") && !result.contains("code")
        && !result.contains("plan") && !result.contains("last_stats") && !result.contains("models")
        && !result.contains("session_stats") && !result.contains("raw_log")) {
        qDebug() << "[AutoAppend] Dropped unsolicited status response:"
                 << result["status"].toString()
                 << "| daemonBusy:" << mDaemonBusy;
        return;
    }

    // --- Priority side-channel command responses (instant performance triggers, dirty RAG, fast state sync) ---
    const int priorityReqId = result.value("request_id").toInt(0);
    if (priorityReqId != 0 && mPriorityCallbacks.contains(priorityReqId)) {
        auto cb = mPriorityCallbacks.take(priorityReqId);
        if (cb) cb(result);
        return;
    }

    // --- Two-Lane Parallel API command responses (Strategy B) ---
    if (priorityReqId != 0 && mParallelJobs.contains(priorityReqId)) {
        ParallelDaemonJob job = mParallelJobs.take(priorityReqId);
        if (mHeavyLaneReqId == priorityReqId) mHeavyLaneReqId = 0;
        if (mFastLaneReqId == priorityReqId) mFastLaneReqId = 0;
        const bool ownedStream = (job.ownsEditorStream && mActiveEditorStreamReqId == priorityReqId);
        if (ownedStream) {
            mActiveEditorStreamReqId = 0;
        }

        qDebug() << "[ParallelAPI] Completed reqId:" << priorityReqId
                 << "| lane:" << job.lane
                 << "| mode:" << job.mode
                 << "| ownedStream:" << ownedStream
                 << "| ttftMs:" << job.ttftMs
                 << "| remainingParallel:" << mParallelJobs.size();

        if (result.contains("error")) {
            if (ownedStream) {
                clearActiveStreamPreview();
                promoteBufferedStreamToEditor();
            }
            const QString errMsg = result["error"].toString();
            const double errSec = (job.startedAtMs > 0)
                ? qMax(0.0, (QDateTime::currentMSecsSinceEpoch() - job.startedAtMs) / 1000.0)
                : 0.0;
            if (mXAutoAppendLog) {
                mXAutoAppendLog->append(
                    QString("<span style='color:#e74c3c;'>[ERROR · %1]</span> (%2s) %3")
                        .arg(job.mode.toUpper()).arg(errSec, 0, 'f', 1).arg(errMsg.left(200).toHtmlEscaped()));
            }
            if (mAutoAppendLog) {
                mAutoAppendLog->append(
                    QString("<span style='color:#e74c3c;'>[ERROR]</span> %1").arg(errMsg.left(200).toHtmlEscaped()));
            }
        } else if (job.callback) {
            job.callback(result, ownedStream, job.ttftMs, job.startedAtMs);
            if (ownedStream) {
                promoteBufferedStreamToEditor();
            }
        } else if (ownedStream) {
            clearActiveStreamPreview();
            promoteBufferedStreamToEditor();
        }

        if (result.contains("last_stats")) {
            tryUpdateSessionStats();
        }
        updateParallelStatusText();
        updateCancelButtonState();
        processXAppendQueue();
        processAppendQueue();
        processRagVerifyQueue();
        return;
    }

    // --- Regular command responses ---
    if (mDaemonBusy) {
        const int respReqId = result.value("request_id").toInt(0);
        if (mActiveRequestId != 0 && respReqId != 0 && respReqId != mActiveRequestId) {
            qDebug() << "[AiAssist] Dropping stale daemon response for request_id:" << respReqId
                     << "(active:" << mActiveRequestId << ")";
            return;
        }

        mDaemonBusy = false;
        mActiveRequestId = 0;
        setProcessingState(false);
        qDebug() << "[AutoAppend] Command response received, mDaemonBusy -> false"
                 << "| hasError:" << result.contains("error")
                 << "| hasCode:" << result.contains("code")
                 << "| hasCallback:" << (mCurrentCallback != nullptr);
        
        if (result.contains("error")) {
            clearActiveStreamPreview();
            QString errMsg = result["error"].toString();
            mAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[ERROR]</span> %1").arg(errMsg.left(200).toHtmlEscaped()));
            if (mXActivePromptId != 0) {
                double errSec = finishXPromptTimer(QStringLiteral("#e74c3c"));
                if (mXAutoAppendLog) {
                    mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[ERROR]</span> (%1s) %2")
                        .arg(errSec, 0, 'f', 1).arg(errMsg.left(200).toHtmlEscaped()));
                }
                mCurrentCallback = nullptr;
                processXAppendQueue();
            }
            QMessageBox::critical(this, tr("Backend Error"),
                                  errMsg + "\n\n" + result["traceback"].toString());
        } else if (mCurrentCallback) {
            auto cb = std::move(mCurrentCallback);
            mCurrentCallback = nullptr;
            cb(result);
        }

        if (result.contains("last_stats")) {
            if (!mDaemonBusy) {
                mFullStatusText = tr("Ready");
                mStatusBtn->setText(mFullStatusText);
            }
            tryUpdateSessionStats();
        }

        // Drain any queued auto-append / X-Append blocks now that the daemon is free
        processAppendQueue();
        processXAppendQueue();
        processRagVerifyQueue();
    } else {
        qDebug() << "[AutoAppend] WARNING: response received but mDaemonBusy was false."
                 << "Keys:" << result.keys();
    }
}

void AiAssistWidget::beginStreamTarget(StreamTarget target,
                                       QPlainTextEdit* planBox,
                                       const QString& headerPreview,
                                       bool insertBeforeHistoryEnd) {
    clearActiveStreamPreview();
    mStreamTarget = target;
    mStreamPlanBox = planBox;
    mStreamPendingHeader = headerPreview;
    mStreamInsertBeforeHistoryEnd = insertBeforeHistoryEnd;
    mStreamHasInserted = false;
    mStreamOuterStartPos = -1;
    mStreamStartPos = -1;
    mStreamEndPos = -1;
    mStreamOuterEndPos = -1;
    if (target == StreamTarget::Code) {
        mStreamDoc = Main::instance()->documentManager()->activeDocument();
    } else {
        mStreamDoc = nullptr;
    }
}

void AiAssistWidget::appendStreamDelta(const QString& targetStr, int reqId, const QString& delta) {
    const bool isActiveParallelStream = (mActiveEditorStreamReqId != 0 && reqId == mActiveEditorStreamReqId);
    if ((!mDaemonBusy && !isActiveParallelStream) || delta.isEmpty())
        return;
    if (!isActiveParallelStream && mActiveRequestId != 0 && reqId != 0 && reqId != mActiveRequestId)
        return;

    if (targetStr == QLatin1String("plan") && mStreamTarget == StreamTarget::Plan && mStreamPlanBox) {
        if (!mStreamHasInserted) {
            mStreamPlanBox->clear();
            mStreamHasInserted = true;
        }
        QTextCursor c = mStreamPlanBox->textCursor();
        c.movePosition(QTextCursor::End);
        c.insertText(delta);
        mStreamPlanBox->setTextCursor(c);
        mStreamPlanBox->ensureCursorVisible();
        return;
    }

    if (targetStr == QLatin1String("code") && mStreamTarget == StreamTarget::Code) {
        if (!mStreamDoc) {
            mStreamDoc = Main::instance()->documentManager()->activeDocument();
        }
        if (!mStreamDoc)
            return;

        QTextDocument* textDoc = mStreamDoc->textDocument();
        if (!mStreamHasInserted) {
            QTextCursor cursor(textDoc);
            const QString prefix = mStreamPendingHeader.isEmpty()
                ? QString()
                : (mStreamPendingHeader + QLatin1String("\n"));

            int historyIdx = -1;
            if (mStreamInsertBeforeHistoryEnd) {
                historyIdx = textDoc->toPlainText().lastIndexOf(QStringLiteral("//History.end;"));
            }

            if (historyIdx != -1) {
                cursor.setPosition(historyIdx);
                const QString body = prefix + delta;
                mStreamOuterStartPos = historyIdx;
                mStreamStartPos = historyIdx;
                cursor.insertText(body + QLatin1String("\n\n"));
                mStreamEndPos = mStreamStartPos + body.length();
                mStreamOuterEndPos = mStreamEndPos + 2;
            } else {
                cursor.movePosition(QTextCursor::End);
                mStreamOuterStartPos = cursor.position();
                const QString body = prefix + delta;
                mStreamStartPos = mStreamOuterStartPos + 2;
                cursor.insertText(QLatin1String("\n\n") + body);
                mStreamEndPos = mStreamStartPos + body.length();
                mStreamOuterEndPos = mStreamEndPos;
            }
            mStreamHasInserted = true;
        } else {
            const int maxPos = qMax(0, textDoc->characterCount() - 1);
            const int insertPos = qBound(0, mStreamEndPos, maxPos);
            QTextCursor cursor(textDoc);
            cursor.setPosition(insertPos);
            cursor.joinPreviousEditBlock();
            cursor.insertText(delta);
            cursor.endEditBlock();
            mStreamEndPos = insertPos + delta.length();
            mStreamOuterEndPos += delta.length();
        }

        if (MainWindow* mw = MainWindow::instance()) {
            if (MultiEditor* me = mw->multiEditor()) {
                GenericCodeEditor* ed = me->currentEditor();
                if (ed && ed->document() == mStreamDoc) {
                    const int maxViewPos = qMax(0, textDoc->characterCount() - 1);
                    QTextCursor viewCursor = ed->textCursor();
                    viewCursor.setPosition(qBound(0, mStreamEndPos, maxViewPos));
                    ed->setTextCursor(viewCursor);
                    ed->ensureCursorVisible();
                }
            }
        }
    }
}

int AiAssistWidget::commitStreamedCodeBlock(Document* doc, const QString& finalBlockWithHeader,
                                            bool insertBeforeHistoryEnd, int& outLen,
                                            int* outOuterStart, int* outOuterLen) {
    const bool hadStream = mStreamHasInserted
        && (mStreamTarget == StreamTarget::Code)
        && (mStreamDoc == doc)
        && (mStreamStartPos >= 0)
        && (mStreamEndPos >= mStreamStartPos);
    const int streamOuterStart = mStreamOuterStartPos;
    const int streamStart = mStreamStartPos;
    const int streamEnd = mStreamEndPos;
    const int streamOuterEnd = mStreamOuterEndPos;

    mStreamTarget = StreamTarget::None;
    mStreamPlanBox = nullptr;
    mStreamDoc = nullptr;
    mStreamHasInserted = false;
    mStreamOuterStartPos = -1;
    mStreamStartPos = -1;
    mStreamEndPos = -1;
    mStreamOuterEndPos = -1;
    mStreamPendingHeader.clear();

    outLen = finalBlockWithHeader.length();
    if (!doc) {
        if (outOuterStart) *outOuterStart = -1;
        if (outOuterLen) *outOuterLen = 0;
        return 0;
    }

    QTextDocument* textDoc = doc->textDocument();
    if (hadStream) {
        const int maxPos = qMax(0, textDoc->characterCount() - 1);
        const int s = qBound(0, streamStart, maxPos);
        const int e = qBound(s, streamEnd, maxPos);
        QTextCursor cursor(textDoc);
        cursor.setPosition(s);
        cursor.setPosition(e, QTextCursor::KeepAnchor);
        cursor.insertText(finalBlockWithHeader);

        const int deltaLen = finalBlockWithHeader.length() - (e - s);
        const int finalOuterStart = qMax(0, streamOuterStart);
        const int finalOuterEnd = qMax(finalOuterStart, streamOuterEnd + deltaLen);
        if (outOuterStart) *outOuterStart = finalOuterStart;
        if (outOuterLen) *outOuterLen = finalOuterEnd - finalOuterStart;
        if (MainWindow* mw = MainWindow::instance()) {
            if (MultiEditor* me = mw->multiEditor()) {
                GenericCodeEditor* ed = me->currentEditor();
                if (ed && ed->document() == doc) {
                    const int maxViewPos = qMax(0, textDoc->characterCount() - 1);
                    QTextCursor viewCursor = ed->textCursor();
                    viewCursor.setPosition(qBound(0, s + finalBlockWithHeader.length(), maxViewPos));
                    ed->setTextCursor(viewCursor);
                    ed->ensureCursorVisible();
                }
            }
        }
        return s;
    }

    QTextCursor cursor(textDoc);
    int historyIdx = -1;
    if (insertBeforeHistoryEnd) {
        historyIdx = textDoc->toPlainText().lastIndexOf(QStringLiteral("//History.end;"));
    }
    int codeStartPos = 0;
    int outerStart = 0;
    int outerLen = 0;
    if (historyIdx != -1) {
        cursor.setPosition(historyIdx);
        outerStart = historyIdx;
        codeStartPos = historyIdx;
        const QString chunk = finalBlockWithHeader + QLatin1String("\n\n");
        cursor.insertText(chunk);
        outerLen = chunk.length();
    } else {
        cursor.movePosition(QTextCursor::End);
        outerStart = cursor.position();
        codeStartPos = outerStart + 2;
        const QString chunk = QLatin1String("\n\n") + finalBlockWithHeader;
        cursor.insertText(chunk);
        outerLen = chunk.length();
    }
    if (outOuterStart) *outOuterStart = outerStart;
    if (outOuterLen) *outOuterLen = outerLen;
    return codeStartPos;
}

void AiAssistWidget::clearActiveStreamPreview() {
    if (mStreamTarget == StreamTarget::Code && mStreamHasInserted && mStreamDoc) {
        QTextDocument* textDoc = mStreamDoc->textDocument();
        const int maxPos = qMax(0, textDoc->characterCount() - 1);
        const int s = qBound(0, mStreamOuterStartPos, maxPos);
        const int e = qBound(s, mStreamOuterEndPos, maxPos);
        if (e > s) {
            QTextCursor cursor(textDoc);
            cursor.setPosition(s);
            cursor.setPosition(e, QTextCursor::KeepAnchor);
            cursor.removeSelectedText();
        }
    }
    mStreamTarget = StreamTarget::None;
    mStreamPlanBox = nullptr;
    mStreamDoc = nullptr;
    mStreamHasInserted = false;
    mStreamOuterStartPos = -1;
    mStreamStartPos = -1;
    mStreamEndPos = -1;
    mStreamOuterEndPos = -1;
    mStreamPendingHeader.clear();
}

void AiAssistWidget::flashFailedBlockRedAndRemove(Document* doc, int startPos, int length,
                                                  std::function<void()> onRemoved) {
    if (!doc || startPos < 0 || length <= 0) {
        if (onRemoved) onRemoved();
        return;
    }

    QTextDocument* textDoc = doc->textDocument();
    const int maxPos = qMax(0, textDoc->characterCount() - 1);
    const int s = qBound(0, startPos, maxPos);
    const int e = qBound(s, startPos + length, maxPos);
    if (e <= s) {
        if (onRemoved) onRemoved();
        return;
    }

    QTextCharFormat flashFmt;
    flashFmt.setBackground(QColor(180, 35, 35, 160));
    flashFmt.setForeground(QColor(255, 225, 225));
    QTextCursor flashCursor(textDoc);
    flashCursor.setPosition(s);
    flashCursor.setPosition(e, QTextCursor::KeepAnchor);
    flashCursor.mergeCharFormat(flashFmt);

    QPointer<Document> docPtr(doc);
    QTimer::singleShot(350, this, [docPtr, s, len = e - s, onRemoved]() {
        if (docPtr) {
            QTextDocument* td = docPtr->textDocument();
            const int curMax = qMax(0, td->characterCount() - 1);
            const int rs = qBound(0, s, curMax);
            const int re = qBound(rs, s + len, curMax);
            if (re > rs) {
                QTextCursor removeCursor(td);
                removeCursor.setPosition(rs);
                removeCursor.setPosition(re, QTextCursor::KeepAnchor);
                removeCursor.removeSelectedText();
            }
        }
        if (onRemoved) onRemoved();
    });
}

void AiAssistWidget::runBackendCommand(const QString& command, const QJsonObject& data,
                                       std::function<void(const QJsonObject&)> callback) {
    if (mDaemonBusy || mCurrentProcess) {
        qDebug() << "[AutoAppend] runBackendCommand REJECTED:" << command
                 << "| mDaemonBusy:" << mDaemonBusy
                 << "| mCurrentProcess:" << (mCurrentProcess != nullptr);
        mAutoAppendLog->append(QString("<span style='color:#f39c12;'>[BLOCKED]</span> Command '%1' rejected — daemon busy").arg(command));
        QMessageBox::warning(this, tr("Busy"), tr("A command is already running. Please wait."));
        return;
    }

    // Merge base payload data (active file, model, temperature) into finalData
    QJsonObject finalData = data;
    QJsonObject base = basePayload();
    for (auto it = base.begin(); it != base.end(); ++it) {
        if (!finalData.contains(it.key())) {
            finalData[it.key()] = it.value();
        }
    }
    
    // Add command routing key for the daemon
    finalData["command"] = command;

    if (!mDaemonProcess || !mDaemonReady) {
        // Fallback for sync commands or if daemon failed to start
        QTemporaryFile* tempFile = new QTemporaryFile(QDir::tempPath() + "/sc-ai-XXXXXX.json");
        tempFile->setAutoRemove(true);
        if (!tempFile->open()) {
            QMessageBox::critical(this, tr("Error"), tr("Failed to create temporary file."));
            delete tempFile;
            return;
        }

        QJsonDocument jsonDoc(finalData);
        tempFile->write(jsonDoc.toJson(QJsonDocument::Compact));
        QString tempPath = tempFile->fileName();
        tempFile->close();

        mCurrentCallback = callback;
        mCurrentProcess = new QProcess(this);
        mCurrentOutput.clear();
        mCurrentErrorOutput.clear();

        QString scriptPath = backendScriptPath();
        mCurrentProcess->setWorkingDirectory(QFileInfo(scriptPath).absolutePath());

        connect(mCurrentProcess, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                this, &AiAssistWidget::onProcessFinished);

        connect(mCurrentProcess, &QProcess::readyReadStandardError, this, [this]() {
            if (!mCurrentProcess) return;
            QByteArray err = mCurrentProcess->readAllStandardError();
            mCurrentErrorOutput.append(err);
            QString text = QString::fromUtf8(err).trimmed();
            if (!text.isEmpty()) {
                QStringList lines = text.split('\n', Qt::SkipEmptyParts);
                if (!lines.isEmpty()) {
                    QString statusText = lines.last().trimmed();
                    if (statusText.length() > 60) statusText = statusText.left(60) + "...";
                    mFullStatusText = statusText;
                    mStatusBtn->setText(statusText.left(30) + (statusText.length() > 30 ? "..." : ""));
                }
            }
        });

        connect(mCurrentProcess, &QProcess::readyReadStandardOutput, this, [this]() {
            if (!mCurrentProcess) return;
            mCurrentOutput.append(mCurrentProcess->readAllStandardOutput());
        });

        connect(mCurrentProcess, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
                tempFile, &QTemporaryFile::deleteLater);

        setProcessingState(true);
        QStringList args;
        args << scriptPath << command << tempPath;
        mCurrentProcess->start(pythonPath(), args);
        return;
    }

    // Fast path: Use persistent daemon
    mActiveRequestId = ++mRequestSeq;
    finalData["request_id"] = mActiveRequestId;
    mCurrentCallback = callback;
    mDaemonBusy = true;
    setProcessingState(true);
    
    QJsonDocument jsonDoc(finalData);
    QByteArray payload = jsonDoc.toJson(QJsonDocument::Compact) + "\n";
    qDebug() << "[AutoAppend] Sending daemon command:" << command
             << "| payload size:" << payload.size() << "bytes";
    mDaemonProcess->write(payload);
}

void AiAssistWidget::runPriorityBackendCommand(const QString& command, const QJsonObject& data,
                                               std::function<void(const QJsonObject&)> callback) {
    if (!mDaemonProcess || !mDaemonReady || mDaemonProcess->state() != QProcess::Running) {
        if (callback) {
            QJsonObject errObj;
            errObj["error"] = QStringLiteral("AI daemon not ready");
            callback(errObj);
        }
        return;
    }

    QJsonObject finalData = data;
    QJsonObject base = basePayload();
    for (auto it = base.begin(); it != base.end(); ++it) {
        if (!finalData.contains(it.key())) {
            finalData[it.key()] = it.value();
        }
    }
    finalData["command"] = command;
    const int reqId = ++mRequestSeq;
    finalData["request_id"] = reqId;
    if (callback) {
        mPriorityCallbacks.insert(reqId, std::move(callback));
    }

    QJsonDocument jsonDoc(finalData);
    QByteArray payload = jsonDoc.toJson(QJsonDocument::Compact) + "\n";
    mDaemonProcess->write(payload);
}

bool AiAssistWidget::isHeavyXAppendMode(const QString& mode) {
    const QString m = mode.trimmed().toLower();
    return (m == QLatin1String("compose") || m == QLatin1String("design") || m == QLatin1String("generate"));
}

bool AiAssistWidget::isXAppendLaneFree(const QString& mode) const {
    if (mDaemonBusy || mCurrentProcess != nullptr)
        return false;
    return isHeavyXAppendMode(mode) ? (mHeavyLaneReqId == 0) : (mFastLaneReqId == 0);
}

int AiAssistWidget::runParallelBackendCommand(
    const QString& command,
    const QJsonObject& data,
    const QString& lane,
    const QString& mode,
    const QString& prompt,
    const QString& model,
    const QString& previewHeader,
    std::function<void(const QJsonObject&, bool, int, qint64)> callback) {
    if (!mDaemonProcess || !mDaemonReady || mDaemonProcess->state() != QProcess::Running) {
        if (callback) {
            QJsonObject errObj;
            errObj["error"] = QStringLiteral("AI daemon not ready");
            callback(errObj, false, -1, QDateTime::currentMSecsSinceEpoch());
        }
        return 0;
    }

    QJsonObject finalData = data;
    QJsonObject base = basePayload();
    for (auto it = base.begin(); it != base.end(); ++it) {
        if (!finalData.contains(it.key())) {
            finalData[it.key()] = it.value();
        }
    }
    finalData["command"] = command;
    const int reqId = ++mRequestSeq;
    finalData["request_id"] = reqId;

    ParallelDaemonJob job;
    job.reqId = reqId;
    job.command = command;
    job.lane = lane;
    job.mode = mode;
    job.prompt = prompt;
    job.model = model;
    job.previewHeader = previewHeader;
    job.startedAtMs = QDateTime::currentMSecsSinceEpoch();
    job.callback = std::move(callback);
    mParallelJobs.insert(reqId, std::move(job));

    if (lane == QLatin1String("heavy")) {
        mHeavyLaneReqId = reqId;
    } else {
        mFastLaneReqId = reqId;
    }

    QJsonDocument jsonDoc(finalData);
    QByteArray payload = jsonDoc.toJson(QJsonDocument::Compact) + "\n";
    qDebug() << "[ParallelAPI] Dispatching reqId:" << reqId
             << "| lane:" << lane
             << "| mode:" << mode
             << "| activeParallel:" << mParallelJobs.size()
             << "| payloadBytes:" << payload.size();
    mDaemonProcess->write(payload);

    updateParallelStatusText();
    updateCancelButtonState();
    return reqId;
}

void AiAssistWidget::handleParallelStreamDelta(const QString& targetStr, int reqId, const QString& delta) {
    if (delta.isEmpty() || !mParallelJobs.contains(reqId))
        return;

    ParallelDaemonJob& job = mParallelJobs[reqId];
    if (job.ttftMs < 0) {
        job.ttftMs = static_cast<int>(qMax<qint64>(0, QDateTime::currentMSecsSinceEpoch() - job.startedAtMs));
        qDebug() << "[ParallelAPI] TTFT reqId:" << reqId
                 << "| lane:" << job.lane
                 << "| mode:" << job.mode
                 << "| ttftMs:" << job.ttftMs
                 << "| activeEditorStreamReqId:" << mActiveEditorStreamReqId;
    }
    job.streamedChars += delta.length();

    if (targetStr != QLatin1String("code"))
        return;

    // Strategy B (TTFT-First Live Editor Stream + RAM Buffer):
    // Whichever job emits a token while the editor stream lock is free claims it immediately.
    // Any concurrent job buffers its tokens in RAM so two streams NEVER interleave in QTextDocument.
    if (mActiveEditorStreamReqId == 0 && !mDaemonBusy) {
        mActiveEditorStreamReqId = reqId;
        job.ownsEditorStream = true;
        beginStreamTarget(StreamTarget::Code, nullptr, job.previewHeader, true);
        if (!job.streamBuffer.isEmpty()) {
            const QString buffered = job.streamBuffer;
            job.streamBuffer.clear();
            appendStreamDelta(targetStr, reqId, buffered);
        }
        appendStreamDelta(targetStr, reqId, delta);
    } else if (mActiveEditorStreamReqId == reqId && job.ownsEditorStream) {
        appendStreamDelta(targetStr, reqId, delta);
    } else {
        job.streamBuffer.append(delta);
    }

    updateParallelStatusText();
}

void AiAssistWidget::promoteBufferedStreamToEditor() {
    if (mActiveEditorStreamReqId != 0 || mDaemonBusy || mParallelJobs.isEmpty())
        return;

    // Find an active parallel job that already has buffered tokens waiting for the editor stream.
    int bestReqId = 0;
    qint64 bestStart = std::numeric_limits<qint64>::max();
    for (auto it = mParallelJobs.begin(); it != mParallelJobs.end(); ++it) {
        if (!it.value().streamBuffer.isEmpty() && it.value().startedAtMs < bestStart) {
            bestStart = it.value().startedAtMs;
            bestReqId = it.key();
        }
    }
    if (bestReqId == 0)
        return;

    ParallelDaemonJob& nextJob = mParallelJobs[bestReqId];
    mActiveEditorStreamReqId = bestReqId;
    nextJob.ownsEditorStream = true;
    beginStreamTarget(StreamTarget::Code, nullptr, nextJob.previewHeader, true);
    const QString buffered = nextJob.streamBuffer;
    nextJob.streamBuffer.clear();
    appendStreamDelta(QStringLiteral("code"), bestReqId, buffered);
    qDebug() << "[ParallelAPI] Promoted buffered stream to live editor | reqId:" << bestReqId
             << "| mode:" << nextJob.mode << "| flushedChars:" << buffered.length();
    updateParallelStatusText();
}

void AiAssistWidget::cancelParallelJob(int reqId) {
    if (!mParallelJobs.contains(reqId))
        return;
    ParallelDaemonJob job = mParallelJobs.take(reqId);
    if (mHeavyLaneReqId == reqId) mHeavyLaneReqId = 0;
    if (mFastLaneReqId == reqId) mFastLaneReqId = 0;
    const bool ownedStream = (job.ownsEditorStream && mActiveEditorStreamReqId == reqId);
    if (ownedStream) {
        mActiveEditorStreamReqId = 0;
        clearActiveStreamPreview();
        promoteBufferedStreamToEditor();
    }
    if (mDaemonProcess && mDaemonReady) {
        QJsonObject cancelCmd;
        cancelCmd["command"] = QStringLiteral("cancel");
        cancelCmd["request_id"] = reqId;
        mDaemonProcess->write(QJsonDocument(cancelCmd).toJson(QJsonDocument::Compact) + "\n");
    }
    if (mXAutoAppendLog) {
        mXAutoAppendLog->append(
            QString("<span style='color:#e67e22;'>[QUEUE]</span> Cancelled %1 lane (%2) prompt.")
                .arg(job.lane.toUpper(), job.mode.toUpper()));
    }
    updateParallelStatusText();
    updateCancelButtonState();
    processXAppendQueue();
}

void AiAssistWidget::updateParallelStatusText() {
    if (!mStatusBtn)
        return;
    if (mParallelJobs.isEmpty()) {
        if (!mDaemonBusy && !mValidationBusy && !mXFallbackInFlight && !mXErrorCheckInFlight) {
            mFullStatusText = tr("Ready");
            mStatusBtn->setText(mFullStatusText);
        }
        return;
    }
    QStringList parts;
    QList<int> ids = mParallelJobs.keys();
    std::sort(ids.begin(), ids.end());
    for (int id : ids) {
        const ParallelDaemonJob& j = mParallelJobs[id];
        QString state = j.ownsEditorStream
            ? tr("live %1c").arg(j.streamedChars)
            : (j.streamedChars > 0 ? tr("buf %1c").arg(j.streamedChars) : tr("thinking"));
        parts << QString("%1:%2").arg(j.mode.toUpper(), state);
    }
    mFullStatusText = QString("Parallel (%1): %2").arg(mParallelJobs.size()).arg(parts.join(QStringLiteral(" | ")));
    mStatusBtn->setText(mFullStatusText.length() > 48 ? (mFullStatusText.left(48) + QStringLiteral("...")) : mFullStatusText);
}

void AiAssistWidget::onProcessFinished(int exitCode, QProcess::ExitStatus exitStatus) {
    if (!mCurrentProcess) {
        setProcessingState(false);
        return;
    }

    QByteArray output = mCurrentOutput;
    QByteArray errOutput = mCurrentErrorOutput;

    mCurrentProcess->deleteLater();
    mCurrentProcess = nullptr;
    setProcessingState(false);

    if (exitStatus != QProcess::NormalExit || exitCode != 0) {
        QString errorMsg = QString::fromUtf8(errOutput);
        
        // Try parsing JSON output from stdout to see if there is a clean traceback
        QJsonDocument errDoc = QJsonDocument::fromJson(output);
        if (!errDoc.isNull() && errDoc.isObject() && errDoc.object().contains("error")) {
            QString pyErr = errDoc.object()["error"].toString();
            QString trace = errDoc.object()["traceback"].toString();
            errorMsg = pyErr + "\n\n" + trace;
        } else if (errorMsg.isEmpty()) {
            errorMsg = QString::fromUtf8(output);
        }
        
        QMessageBox::warning(this, tr("Backend Error"),
                            tr("Command failed:\n%1").arg(errorMsg.left(800)));
        return;
    }

    // Parse JSON response
    QJsonParseError parseError;
    QJsonDocument doc = QJsonDocument::fromJson(output, &parseError);
    if (parseError.error != QJsonParseError::NoError) {
        QMessageBox::warning(this, tr("Parse Error"),
                            tr("Failed to parse backend response:\n%1\n\nRaw output:\n%2")
                            .arg(parseError.errorString())
                            .arg(QString::fromUtf8(output).left(300)));
        return;
    }

    QJsonObject result = doc.object();

    // Check for error in response
    if (result.contains("error")) {
        QMessageBox::warning(this, tr("Backend Error"),
                            tr("Error: %1").arg(result["error"].toString()));
        return;
    }

    // Call the callback with the result
    if (mCurrentCallback) {
        auto cb = std::move(mCurrentCallback);
        mCurrentCallback = nullptr;
        cb(result);
    }
        
    // Look for performance stats appended to the JSON output
    if (result.contains("last_stats")) {
        QJsonObject stats = result["last_stats"].toObject();
        double time_s = stats["time_s"].toDouble();
        double cost = stats["cost"].toDouble();
        double ctx_usage = stats["context_usage_pct"].toDouble();
        
        QString statusMsg = tr("Done: %1s — $%2").arg(time_s).arg(cost, 0, 'f', 5);
        mFullStatusText = statusMsg;
        if (statusMsg.length() > 25) statusMsg = statusMsg.left(25) + "...";
        mStatusBtn->setText(statusMsg);
        
        // Automatically fetch new aggregated session stats to update top button
        tryUpdateSessionStats();
    }
}

// --- Session Stats Handlers ---

void AiAssistWidget::tryUpdateSessionStats() {
    QJsonObject data = basePayload();
    QProcess* proc = new QProcess(this);
    proc->setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    
    QStringList args;
    args << backendScriptPath() << "get_session_stats" << QJsonDocument(data).toJson(QJsonDocument::Compact);
    
    connect(proc, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            [this, proc](int exitCode, QProcess::ExitStatus exitStatus) {
        if (exitStatus == QProcess::NormalExit && exitCode == 0) {
            QByteArray output = proc->readAllStandardOutput();
            QJsonDocument doc = QJsonDocument::fromJson(output);
            if (!doc.isNull() && doc.isObject()) {
                QJsonObject result = doc.object();
                if (result.contains("session_stats")) {
                    QJsonObject stats = result["session_stats"].toObject();
                    
                    QString costStr = QString::number(stats["total_cost"].toDouble(), 'f', 2);
                    if (stats["any_cost_fb"].toBool()) costStr += " (FB)";
                    mSessionStatsBtn->setText(tr("Session: $%1").arg(costStr));

                    // Eco Label — show 3 key metrics, cache all 5 for the detail dialog
                    mEcoEnergy = stats["total_energy"].toDouble();
                    mEcoGwp = stats["total_gwp"].toDouble();
                    mEcoAdpe = stats["total_adpe"].toDouble();
                    mEcoPe = stats["total_pe"].toDouble();
                    mEcoWcf = stats["total_wcf"].toDouble();
                    mEcoFb = stats["any_eco_fb"].toBool();
                    
                    // Compact label: 3 most relevant metrics
                    QString ecoStr = tr("%1kWh | %2kgCO2 | %3L")
                        .arg(QString::number(mEcoEnergy, 'f', 4))
                        .arg(QString::number(mEcoGwp, 'f', 5))
                        .arg(QString::number(mEcoWcf, 'f', 4));
                    if (mEcoFb) ecoStr += " (FB)";
                    mEcoLabel->setText(ecoStr);

                    // Context Progress Bar - specific to the current model
                    QString currentModel = currentModelKey();
                    QJsonObject providers = stats["providers"].toObject();
                    QString statsKey = currentModel;
                    if (!providers.contains(statsKey) && statsKey.startsWith("openrouter:")) {
                        statsKey = "openrouter/" + statsKey.mid(11);
                    }
                    if (providers.contains(statsKey)) {
                        QJsonObject p = providers[statsKey].toObject();
                        long inTok = p["in_tokens"].toInt();
                        long outTok = p["out_tokens"].toInt();
                        long totalTok = inTok + outTok;
                        long limit = p["context_limit"].toInt();
                        if (limit > 0) {
                            int pct = (int)((double)totalTok / limit * 100.0);
                            // Clamp to 100 for the progress bar display
                            mContextBar->setValue(qMin(pct, 100));
                            mContextLabel->setText(tr("Ctx: %1k").arg(totalTok / 1000));

                            if (pct >= 100) {
                                // Warning: context budget exceeded
                                mContextBar->setStyleSheet(
                                    "QProgressBar { background-color: #2c3e50; border: none; border-radius: 4px; } "
                                    "QProgressBar::chunk { background-color: #e74c3c; border-radius: 4px; }");
                                mContextLabel->setStyleSheet("color: #e74c3c; font-weight: bold;");
                                mContextLabel->setToolTip(tr(
                                    "\u26a0 Context budget exceeded (%1%%).\n"
                                    "Total tokens (%2) surpass this model's context window (%3).\n\n"
                                    "Each API call is independent so generation will still work,\n"
                                    "but individual prompts approaching the limit may cause\n"
                                    "the model to lose coherence, truncate output, or refuse to generate.\n\n"
                                    "Consider starting a new session or switching models.")
                                    .arg(pct).arg(totalTok).arg(limit));
                            } else if (pct >= 80) {
                                // Approaching limit
                                mContextBar->setStyleSheet(
                                    "QProgressBar { background-color: #2c3e50; border: none; border-radius: 4px; } "
                                    "QProgressBar::chunk { background-color: #f39c12; border-radius: 4px; }");
                                mContextLabel->setStyleSheet("color: #f39c12;");
                                mContextLabel->setToolTip(tr("%1 / %2 tokens used (%3%%)").arg(totalTok).arg(limit).arg(pct));
                            } else {
                                // Normal
                                mContextBar->setStyleSheet(
                                    "QProgressBar { background-color: #2c3e50; border: none; border-radius: 4px; } "
                                    "QProgressBar::chunk { background-color: #3498db; border-radius: 4px; }");
                                mContextLabel->setStyleSheet("color: #7f8c8d;");
                                mContextLabel->setToolTip(tr("%1 / %2 tokens used (%3%%)").arg(totalTok).arg(limit).arg(pct));
                            }
                        }
                    } else {
                        mContextBar->setValue(0);
                        mContextLabel->setText(tr("Ctx: 0k"));
                    }

                    // Total Wait Time
                    double totalTime = stats["total_time"].toDouble();
                    mTotalWaitLabel->setText(tr("Wait: %1s").arg(QString::number(totalTime, 'f', 1)));
                }
            }
        }
        proc->deleteLater();
    });
    
    proc->start(pythonPath(), args);
}

void AiAssistWidget::onSessionStatsClicked() {
    QJsonObject data = basePayload();
    QProcess proc;
    proc.setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList args;
    args << backendScriptPath() << "get_session_stats" << QJsonDocument(data).toJson(QJsonDocument::Compact);
    proc.start(pythonPath(), args);
    proc.waitForFinished(5000);

    QByteArray output = proc.readAllStandardOutput();
    QJsonDocument doc = QJsonDocument::fromJson(output);
    if (doc.isNull() || !doc.isObject()) {
        QMessageBox::information(this, tr("Session Stats"), tr("No stats data available yet."));
        return;
    }

    QJsonObject result = doc.object();
    QJsonObject stats = result["session_stats"].toObject();
    
    if (stats.isEmpty() || !stats.contains("providers") || stats["providers"].toObject().isEmpty()) {
        QMessageBox::information(this, tr("Session Stats"), tr("No stats measured in this session yet."));
        return;
    }

    double total_cost = stats["total_cost"].toDouble();
    bool any_cost_fb = stats["any_cost_fb"].toBool();
    double total_time = stats["total_time"].toDouble();
    double total_energy = stats["total_energy"].toDouble();
    QJsonObject providers = stats["providers"].toObject();

    Document* activeDoc = Main::instance()->documentManager()->activeDocument();
    QString fileName = activeDoc ? QFileInfo(activeDoc->filePath()).fileName() : tr("Unknown File");

    QString html = "<html><body style='font-family: Segoe UI, sans-serif; font-size: 10pt; color: #e0e0e0; background: #1a1a1a;'>";
    html += QString("<h2 style='color: #6db3f2;'>AI Session Analytics — %1</h2>").arg(fileName);
    
    QString totalCostStr = QString::number(total_cost, 'f', 5);
    if (any_cost_fb) totalCostStr += " (FB)";

    html += QString("<div style='margin-bottom: 20px; font-size: 11pt; border-bottom: 2px solid #555; padding-bottom: 10px;'>"
                    "<b>Total Accumulative Cost:</b> <span style='color: #a5d6a7;'>$%1</span><br>"
                    "<b>Total Compute Wait Time:</b> <span style='color: #ffcc80;'>%2s</span><br>"
                    "<b>Total Energy Consumed:</b> <span style='color: #81c784;'>%3 kWh</span></div>")
                    .arg(totalCostStr).arg(total_time, 0, 'f', 2).arg(total_energy, 0, 'f', 6);

    QStringList keys = providers.keys();
    for (const QString& providerKey : keys) {
        QJsonObject pStats = providers[providerKey].toObject();
        int calls = pStats["calls"].toInt();
        double pCost = pStats["cost"].toDouble();
        bool pCostFb = pStats["cost_fb"].toBool();
        double pTime = pStats["time"].toDouble();
        int inT = pStats["in_tokens"].toInt();
        int outT = pStats["out_tokens"].toInt();
        double pEnergy = pStats["energy_kwh"].toDouble();
        double pGwp = pStats["gwp_kg"].toDouble();
        int pCtx = pStats["context_limit"].toInt();
        bool pCtxFb = pStats["context_fb"].toBool();

        QString pCostStr = QString::number(pCost, 'f', 5);
        if (pCostFb) pCostStr += " (FB)";
        QString pCtxStr = QString::number(pCtx);
        if (pCtxFb) pCtxStr += " (FB)";

        html += QString(
            "<div style='margin-bottom: 16px; padding: 12px; border: 1px solid #444; border-radius: 6px; background: #2a2a2a;'>"
            "<div style='color: #6db3f2; font-weight: bold; font-size: 11pt; margin-bottom: 6px;'>%1</div>"
            "<table style='color: #e0e0e0; width: 100%; border-collapse: collapse; font-size: 9pt;'>"
            "<tr><td style='width: 35%; color: #aaa;'>Generations:</td><td>%2</td></tr>"
            "<tr><td style='width: 35%; color: #aaa;'>Tokens I/O | Limit:</td><td>%3 / %4 | <b>%5</b></td></tr>"
            "<tr><td style='width: 35%; color: #aaa;'>Compute Time:</td><td><b>%6s</b></td></tr>"
            "<tr><td style='width: 35%; color: #aaa;'>Energy | Carbon:</td><td>%7 kWh | %8 kgCO2eq</td></tr>"
            "<tr><td style='width: 35%; color: #aaa;'>Estimated Cost:</td><td style='color: #a5d6a7;'><b>$%9</b></td></tr>"
            "</table></div>"
        ).arg(providerKey).arg(calls).arg(inT).arg(outT).arg(pCtxStr).arg(pTime, 0, 'f', 2)
         .arg(pEnergy, 0, 'f', 6).arg(pGwp, 0, 'f', 6).arg(pCostStr);
    }

    QDialog dialog(this);
    dialog.setWindowTitle(tr("AI Session Analytics Report"));
    dialog.setMinimumSize(600, 500);
    QVBoxLayout* layout = new QVBoxLayout(&dialog);
    QTextBrowser* view = new QTextBrowser;
    view->setHtml(html);
    layout->addWidget(view);
    
    QPushButton* closeBtn = new QPushButton(tr("Close"));
    connect(closeBtn, &QPushButton::clicked, &dialog, &QDialog::accept);
    layout->addWidget(closeBtn);
    
    dialog.exec();
}

void AiAssistWidget::onSustainabilityClicked() {
    QDialog dialog(this);
    dialog.setWindowTitle(tr("Environmental Impact — Session Details"));
    dialog.resize(540, 560);
    QVBoxLayout* layout = new QVBoxLayout(&dialog);

    QTextBrowser* browser = new QTextBrowser;
    QString html = "<html><body style='font-family: Segoe UI, sans-serif; font-size: 10pt; color: #e0e0e0; background: #1a1a1a;'>";

    // --- Current session measurements ---
    html += "<h2 style='color: #27ae60;'>Session Measurements</h2>";
    
    QString fbNote = mEcoFb 
        ? "<span style='color: #f39c12;'>(FB) Some values are fallback estimates</span>" 
        : "<span style='color: #27ae60;'>All values measured by EcoLogits</span>";
    html += "<p>" + fbNote + "</p>";

    html += "<table style='width: 100%; border-collapse: collapse; margin-bottom: 16px;'>"
            "<tr style='border-bottom: 1px solid #333;'>"
            "<th style='text-align: left; padding: 6px; color: #aaa;'>Metric</th>"
            "<th style='text-align: right; padding: 6px; color: #aaa;'>Value</th>"
            "<th style='text-align: left; padding: 6px; color: #aaa;'>Unit</th></tr>";

    auto addRow = [&](const QString& color, const QString& name, double value, const QString& unit) {
        html += QString("<tr>"
            "<td style='padding: 6px; border-left: 3px solid %1;'><b>%2</b></td>"
            "<td style='text-align: right; padding: 6px; font-family: Consolas, monospace;'>%3</td>"
            "<td style='padding: 6px; color: #999;'>%4</td></tr>")
            .arg(color, name, QString::number(value, 'e', 4), unit);
    };

    addRow("#27ae60", "Energy",  mEcoEnergy, "kWh");
    addRow("#f39c12", "GWP",     mEcoGwp,    "kgCO2eq");
    addRow("#9b59b6", "ADPe",    mEcoAdpe,   "kgSbeq");
    addRow("#e74c3c", "PE",      mEcoPe,     "MJ");
    addRow("#3498db", "WCF",     mEcoWcf,    "L");

    html += "</table>";

    // --- Glossary ---
    html += "<hr style='border-color: #333;'/>";
    html += "<h2 style='color: #27ae60;'>Metric Definitions</h2>";
    
    html += "<div style='margin-bottom: 12px; padding: 10px; background-color: #252525; border-left: 4px solid #27ae60;'>"
            "<b>Energy Consumption (kWh)</b><br/>"
            "<span style='font-size: 9pt; color: #ccc;'>Electricity used by the servers during model inference. "
            "Higher complexity models or longer prompts increase this value.</span></div>";

    html += "<div style='margin-bottom: 12px; padding: 10px; background-color: #252525; border-left: 4px solid #f39c12;'>"
            "<b>GWP — Global Warming Potential (kgCO2eq)</b><br/>"
            "<span style='font-size: 9pt; color: #ccc;'>Carbon footprint including greenhouse gas emissions "
            "from the energy used and the embodied impact of hardware.</span></div>";

    html += "<div style='margin-bottom: 12px; padding: 10px; background-color: #252525; border-left: 4px solid #9b59b6;'>" 
            "<b>ADPe — Abiotic Depletion Potential (kgSbeq)</b><br/>"
            "<span style='font-size: 9pt; color: #ccc;'>Depletion of rare minerals and metals (cobalt, lithium, etc.) "
            "used in manufacturing GPUs and server hardware.</span></div>";

    html += "<div style='margin-bottom: 12px; padding: 10px; background-color: #252525; border-left: 4px solid #e74c3c;'>" 
            "<b>PE — Primary Energy (MJ)</b><br/>"
            "<span style='font-size: 9pt; color: #ccc;'>Total energy from all sources including renewable and non-renewable. "
            "Broader than Energy (kWh) as it includes supply chain conversion losses.</span></div>";

    html += "<div style='margin-bottom: 12px; padding: 10px; background-color: #252525; border-left: 4px solid #3498db;'>"
            "<b>WCF — Water Consumption Footprint (L)</b><br/>"
            "<span style='font-size: 9pt; color: #ccc;'>Freshwater used for cooling data centers and "
            "in the production of the electricity consumed.</span></div>";

    html += "<hr style='border-color: #333;'/>";
    html += "<p style='font-size: 8.5pt; color: #7f8c8d;'><i>Metrics powered by EcoLogits v0.11+ across OpenRouter, google-genai, openai, and anthropic providers.<br/>"
            "Proprietary model architectures are approximate (see per-generation logs for EcoLogits source &amp; uncertainty intervals).</i></p>";
    html += "</body></html>";

    browser->setHtml(html);
    layout->addWidget(browser);
    
    QPushButton* closeBtn = new QPushButton(tr("Close"));
    connect(closeBtn, &QPushButton::clicked, &dialog, &QDialog::accept);
    layout->addWidget(closeBtn);
    
    dialog.exec();
}

void AiAssistWidget::onStatusClicked() {
    if (!mFullStatusText.isEmpty()) {
        QMessageBox::information(this, tr("Status Detail"), mFullStatusText);
    }
}

// --- Auto-Execute ---

void AiAssistWidget::onAutoExecuteToggled(bool checked) {
    if (checked) {
        QMessageBox::warning(this, tr("Warning"),
                            tr("This will make SuperCollider automatically evaluate new lines added to the file. This should be used carefully."));
    }
    Main::instance()->documentManager()->setAutoEvaluateEnabled(checked);
}

// --- Generate tab handlers ---

void AiAssistWidget::onPlanClicked() {
    QString prompt = mGenPrompt->toPlainText().trimmed();
    if (prompt.isEmpty()) return;

    QJsonObject data;
    data["prompt"] = prompt;
    data["use_kb"] = mGenUseKb->isChecked();
    data["include_ending"] = mGenIncludeEnding->isChecked();
    data["model"] = currentModelKey();
    data["sys_msgs"] = QJsonArray::fromStringList(mGenPlanSysMsgs);

    beginStreamTarget(StreamTarget::Plan, mGenPlanOutput);
    runBackendCommand("generate_plan", data, [this](const QJsonObject& result) {
        mStreamTarget = StreamTarget::None;
        mStreamPlanBox = nullptr;
        mStreamHasInserted = false;
        mGenPlanOutput->setPlainText(result["plan"].toString());
    });
}

void AiAssistWidget::onGenerateClicked() {
    QString plan = mGenPlanOutput->toPlainText().trimmed();
    if (plan.isEmpty()) return;

    const QString usedModel = currentModelKey();
    QString prompt = mGenPrompt->toPlainText().trimmed();
    QJsonObject data;
    data["plan"] = plan;
    data["prompt"] = prompt;
    data["use_kb"] = mGenUseKb->isChecked();
    data["include_ending"] = mGenIncludeEnding->isChecked();
    data["model"] = usedModel;
    data["sys_msgs"] = QJsonArray::fromStringList(mGenCodeSysMsgs);

    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
    const QString previewHeader = PromptNavBar::formatHeaderComment(QStringLiteral("generate"), previewIdx, prompt, usedModel);
    beginStreamTarget(StreamTarget::Code, nullptr, previewHeader, false);

    runBackendCommand("generate_code", data, [this, prompt, usedModel](const QJsonObject& result) {
        // Insert generated code into the active document
        QString code = result["code"].toString();
        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
                const QString headerLine = PromptNavBar::formatHeaderComment(QStringLiteral("generate"), navIdx, prompt, usedModel);
                const QString blockWithHeader = headerLine + QStringLiteral("\n") + code.trimmed();
                int blockLen = 0;
                int codeStartPos = commitStreamedCodeBlock(doc, blockWithHeader, false, blockLen);
                registerPromptNavBlock(doc, QStringLiteral("generate"), prompt, codeStartPos, blockWithHeader, usedModel);
                emit xAppendEvaluated(QStringLiteral("generate"), navIdx, code);
            } else {
                clearActiveStreamPreview();
            }
            enqueueRagCandidate(code, prompt, QStringLiteral("generate"), false);
        } else {
            clearActiveStreamPreview();
        }
        mFullStatusText = tr("Code generated and written");
        mStatusBtn->setText(mFullStatusText);
    });
}

// --- Compose tab handlers ---

void AiAssistWidget::onComposePlanClicked() {
    QString prompt = mComposePrompt->toPlainText().trimmed();
    if (prompt.isEmpty()) return;

    QJsonObject data;
    data["prompt"] = prompt;
    data["use_kb"] = mComposeUseKb->isChecked();
    data["model"] = currentModelKey();
    data["mode"] = "compose";
    data["sys_msgs"] = QJsonArray::fromStringList(mComposePlanSysMsgs);

    beginStreamTarget(StreamTarget::Plan, mComposePlanOutput);
    runBackendCommand("generate_plan", data, [this](const QJsonObject& result) {
        mStreamTarget = StreamTarget::None;
        mStreamPlanBox = nullptr;
        mStreamHasInserted = false;
        mComposePlanOutput->setPlainText(result["plan"].toString());
    });
}

void AiAssistWidget::onComposeGenerateClicked() {
    QString plan = mComposePlanOutput->toPlainText().trimmed();
    if (plan.isEmpty()) return;

    const QString usedModel = currentModelKey();
    QString prompt = mComposePrompt->toPlainText().trimmed();
    QJsonObject data;
    data["plan"] = plan;
    data["prompt"] = prompt;
    data["use_kb"] = mComposeUseKb->isChecked();
    data["model"] = usedModel;
    data["mode"] = "compose";
    data["sys_msgs"] = QJsonArray::fromStringList(mComposeCodeSysMsgs);

    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
    const QString previewHeader = PromptNavBar::formatHeaderComment(QStringLiteral("compose"), previewIdx, prompt, usedModel);
    beginStreamTarget(StreamTarget::Code, nullptr, previewHeader, false);

    runBackendCommand("generate_code", data, [this, prompt, usedModel](const QJsonObject& result) {
        QString code = result["code"].toString();
        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
                const QString headerLine = PromptNavBar::formatHeaderComment(QStringLiteral("compose"), navIdx, prompt, usedModel);
                const QString blockWithHeader = headerLine + QStringLiteral("\n") + code.trimmed();
                int blockLen = 0;
                int codeStartPos = commitStreamedCodeBlock(doc, blockWithHeader, false, blockLen);
                registerPromptNavBlock(doc, QStringLiteral("compose"), prompt, codeStartPos, blockWithHeader, usedModel);
                emit xAppendEvaluated(QStringLiteral("compose"), navIdx, code);
            } else {
                clearActiveStreamPreview();
            }
            enqueueRagCandidate(code, prompt, QStringLiteral("compose"), false);
        } else {
            clearActiveStreamPreview();
        }
        mFullStatusText = tr("Composition generated and written");
        mStatusBtn->setText(mFullStatusText);
    });
}

// --- Custom tab handlers ---

void AiAssistWidget::onCustomGenerateClicked() {
    QString prompt = mCustomPrompt->toPlainText().trimmed();
    if (prompt.isEmpty()) return;

    const QString usedModel = currentModelKey();
    QJsonObject data;
    data["prompt"] = prompt;
    data["use_kb"] = mCustomUseKb->isChecked();
    data["model"] = usedModel;
    data["sys_msgs"] = QJsonArray::fromStringList(mCustomSelectedSysMsgs);
    data["mode"] = "custom";

    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
    const QString previewHeader = PromptNavBar::formatHeaderComment(QStringLiteral("custom"), previewIdx, prompt, usedModel);
    beginStreamTarget(StreamTarget::Code, nullptr, previewHeader, false);

    runBackendCommand("custom_generate", data, [this, prompt, usedModel](const QJsonObject& result) {
        QString code = result["code"].toString();
        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
                const QString headerLine = PromptNavBar::formatHeaderComment(QStringLiteral("custom"), navIdx, prompt, usedModel);
                const QString blockWithHeader = headerLine + QStringLiteral("\n") + code.trimmed();
                int blockLen = 0;
                int codeStartPos = commitStreamedCodeBlock(doc, blockWithHeader, false, blockLen);
                registerPromptNavBlock(doc, QStringLiteral("custom"), prompt, codeStartPos, blockWithHeader, usedModel);
                const QString customOriginMode = (code.contains(QStringLiteral("MIDIdef.")) || code.contains(QStringLiteral("~synthGroup")))
                    ? QStringLiteral("design")
                    : (code.contains(QStringLiteral("Tdef(")) ? QStringLiteral("compose") : QStringLiteral("generate"));
                emit xAppendEvaluated(customOriginMode, navIdx, code);
            } else {
                clearActiveStreamPreview();
            }
            enqueueRagCandidate(code, prompt, QStringLiteral("custom"), false);
        } else {
            clearActiveStreamPreview();
        }
        mFullStatusText = tr("Custom snippet generated and written");
        mStatusBtn->setText(mFullStatusText);
    });
}

void AiAssistWidget::onCustomSysEditClicked() {
    openSysMessageEditor(mCustomSelectedSysMsgs);
}

void AiAssistWidget::openSysMessageEditor(QStringList& selectedList) {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    QDir sysDir(scriptDir.filePath("system_messages"));
    
    if (!sysDir.exists()) sysDir.mkpath(".");
    
    // Gather files retaining relative paths
    QStringList relativeFiles;
    QDirIterator it(sysDir.absolutePath(), QStringList() << "*.md" << "*.txt",
                    QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext()) {
        it.next();
        relativeFiles.append(sysDir.relativeFilePath(it.filePath()));
    }
    
    // Ordered list where checked items are at the top in their saved order
    QStringList orderedFiles;
    for (const QString& sel : selectedList) {
        if (relativeFiles.contains(sel)) {
            orderedFiles.append(sel);
            relativeFiles.removeAll(sel);
        }
    }
    orderedFiles.append(relativeFiles);
    
    QDialog dlg(this);
    dlg.setWindowTitle(tr("Custom System Messages (Drag to re-order)"));
    dlg.resize(1000, 700);
    
    QVBoxLayout* entireLay = new QVBoxLayout(&dlg);
    
    // Top half: Editor
    QHBoxLayout* mainLay = new QHBoxLayout;
    entireLay->addLayout(mainLay, 2);
    
    // List on left
    QVBoxLayout* leftLay = new QVBoxLayout;
    QListWidget* fileList = new QListWidget;
    fileList->setFixedWidth(300);
    fileList->setDragDropMode(QAbstractItemView::InternalMove);
    for (const QString& file : orderedFiles) {
        QListWidgetItem* item = new QListWidgetItem(file, fileList);
        item->setFlags(item->flags() | Qt::ItemIsUserCheckable | Qt::ItemIsDragEnabled);
        item->setCheckState(selectedList.contains(file) ? Qt::Checked : Qt::Unchecked);
    }
    leftLay->addWidget(fileList);
    
    QPushButton* newBtn = new QPushButton(tr("New Message..."));
    leftLay->addWidget(newBtn);
    mainLay->addLayout(leftLay);
    
    // Editor and Save button on right
    QVBoxLayout* rightLay = new QVBoxLayout;
    QPlainTextEdit* editor = new QPlainTextEdit;
    editor->setPlaceholderText(tr("Select a file from the list to edit its content here.\nLines will not be wrapped automatically."));
    editor->setLineWrapMode(QPlainTextEdit::NoWrap);
    rightLay->addWidget(editor);
    
    QPushButton* saveBtn = new QPushButton(tr("Save File"));
    rightLay->addWidget(saveBtn);
    mainLay->addLayout(rightLay);
    
    // Bottom half: Preview
    entireLay->addWidget(new QLabel(tr("Prompt Preview (concatenation order matches list order):")));
    QPlainTextEdit* previewEditor = new QPlainTextEdit;
    previewEditor->setReadOnly(true);
    previewEditor->setStyleSheet("background-color: #222; color: #ccc;");
    entireLay->addWidget(previewEditor, 1);
    
    QString currentFilePath;
    
    auto updatePreview = [&]() {
        QString fullPreview = "";
        for(int i = 0; i < fileList->count(); ++i) {
            QListWidgetItem* item = fileList->item(i);
            if(item->checkState() == Qt::Checked) {
                QString path = sysDir.filePath(item->text());
                QFile f(path);
                if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
                    if (!fullPreview.isEmpty()) fullPreview += "\n\n=== ADDITIONAL INSTRUCTION ===\n\n";
                    fullPreview += QString::fromUtf8(f.readAll()).trimmed();
                }
            }
        }
        previewEditor->setPlainText(fullPreview);
    };

    QObject::connect(fileList, &QListWidget::itemChanged, updatePreview);
    QObject::connect(fileList->model(), &QAbstractItemModel::rowsMoved, updatePreview);
    
    QObject::connect(fileList, &QListWidget::currentTextChanged, [&](const QString& fileName) {
        currentFilePath = sysDir.filePath(fileName);
        QFile f(currentFilePath);
        if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
            editor->setPlainText(QString::fromUtf8(f.readAll()));
        } else {
            editor->clear();
        }
    });

    QObject::connect(newBtn, &QPushButton::clicked, [&]() {
        bool ok;
        QString text = QInputDialog::getText(&dlg, tr("New Custom Message"),
                                             tr("Enter filename (e.g. custom/my_new_rule.md):"), QLineEdit::Normal,
                                             "custom/new_rule.md", &ok);
        if (ok && !text.isEmpty()) {
            QFile newFile(sysDir.filePath(text));
            QFileInfo fi(newFile);
            sysDir.mkpath(fi.absolutePath()); 
            if (newFile.open(QIODevice::WriteOnly | QIODevice::Text)) {
                newFile.write("Write your custom rules here...");
                newFile.close();
                QListWidgetItem* item = new QListWidgetItem(text, fileList);
                item->setFlags(item->flags() | Qt::ItemIsUserCheckable | Qt::ItemIsDragEnabled);
                item->setCheckState(Qt::Checked);
                fileList->setCurrentItem(item);
                updatePreview();
            }
        }
    });
    
    QObject::connect(saveBtn, &QPushButton::clicked, [&]() {
        if (currentFilePath.isEmpty()) return;
        QFile f(currentFilePath);
        if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
            f.write(editor->toPlainText().toUtf8());
            QMessageBox::information(&dlg, tr("Saved"), tr("File saved successfully."));
            updatePreview();
        } else {
            QMessageBox::warning(&dlg, tr("Error"), tr("Could not save to file."));
        }
    });

    if (fileList->count() > 0) {
        fileList->setCurrentRow(0);
    }
    updatePreview();
    
    // Accept / Cancel row
    QHBoxLayout* bottomBtnRow = new QHBoxLayout;
    bottomBtnRow->addStretch();
    QPushButton* cancelBtn = new QPushButton(tr("Cancel"));
    QPushButton* acceptBtn = new QPushButton(tr("Accept Checked"));
    bottomBtnRow->addWidget(cancelBtn);
    bottomBtnRow->addWidget(acceptBtn);
    entireLay->addLayout(bottomBtnRow);
    
    QObject::connect(cancelBtn, &QPushButton::clicked, &dlg, &QDialog::reject);
    QObject::connect(acceptBtn, &QPushButton::clicked, [&]() {
        selectedList.clear();
        for(int i = 0; i < fileList->count(); ++i) {
            QListWidgetItem* item = fileList->item(i);
            if(item->checkState() == Qt::Checked) {
                selectedList.append(item->text());
            }
        }
        // Persist as new default
        saveSysMsgDefaults();
        dlg.accept();
    });

    dlg.exec();
}

// --- Design tab handlers ---

void AiAssistWidget::onDesignPlanClicked() {
    QString prompt = mDesignPrompt->toPlainText().trimmed();
    if (prompt.isEmpty()) return;

    QJsonObject data;
    data["prompt"] = prompt;
    data["use_kb"] = mDesignUseKb->isChecked();
    data["model"] = currentModelKey();
    data["mode"] = "design";
    data["sys_msgs"] = QJsonArray::fromStringList(mDesignPlanSysMsgs);

    beginStreamTarget(StreamTarget::Plan, mDesignPlanOutput);
    runBackendCommand("generate_plan", data, [this](const QJsonObject& result) {
        mStreamTarget = StreamTarget::None;
        mStreamPlanBox = nullptr;
        mStreamHasInserted = false;
        mDesignPlanOutput->setPlainText(result["plan"].toString());
    });
}

void AiAssistWidget::onDesignGenerateClicked() {
    QString plan = mDesignPlanOutput->toPlainText().trimmed();
    if (plan.isEmpty()) return;

    const QString usedModel = currentModelKey();
    QString prompt = mDesignPrompt->toPlainText().trimmed();
    QJsonObject data;
    data["plan"] = plan;
    data["prompt"] = prompt;
    data["use_kb"] = mDesignUseKb->isChecked();
    data["model"] = usedModel;
    data["mode"] = "design";
    data["sys_msgs"] = QJsonArray::fromStringList(mDesignCodeSysMsgs);

    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
    const QString previewHeader = PromptNavBar::formatHeaderComment(QStringLiteral("design"), previewIdx, prompt, usedModel);
    beginStreamTarget(StreamTarget::Code, nullptr, previewHeader, false);

    runBackendCommand("generate_code", data, [this, prompt, usedModel](const QJsonObject& result) {
        QString code = result["code"].toString();
        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
                const QString headerLine = PromptNavBar::formatHeaderComment(QStringLiteral("design"), navIdx, prompt, usedModel);
                const QString blockWithHeader = headerLine + QStringLiteral("\n") + code.trimmed();
                int blockLen = 0;
                int codeStartPos = commitStreamedCodeBlock(doc, blockWithHeader, false, blockLen);
                registerPromptNavBlock(doc, QStringLiteral("design"), prompt, codeStartPos, blockWithHeader, usedModel);
                emit xAppendEvaluated(QStringLiteral("design"), navIdx, code);
            } else {
                clearActiveStreamPreview();
            }
            enqueueRagCandidate(code, prompt, QStringLiteral("design"), false);
        } else {
            clearActiveStreamPreview();
        }
        mFullStatusText = tr("Design generated and written");
        mStatusBtn->setText(mFullStatusText);
    });
}

// --- Append tab handler ---

void AiAssistWidget::onAppendClicked() {
    QString prompt = mAppendPrompt->toPlainText().trimmed();
    if (prompt.isEmpty()) return;
    submitAppendForBlock(prompt, false);
}

void AiAssistWidget::onDictateMuteToggled() {
    if (!mDaemonProcess || !mDaemonReady) {
        mDictateMuteBtn->setChecked(false);
        return;
    }

    mDictationMuted = mDictateMuteBtn->isChecked();
    if (mXDictateMuteBtn && mXDictateMuteBtn->isChecked() != mDictationMuted) {
        QSignalBlocker b(mXDictateMuteBtn);
        mXDictateMuteBtn->setChecked(mDictationMuted);
    }

    QJsonObject cmd;
    cmd["command"] = QStringLiteral("mute_dictation");
    cmd["muted"] = mDictationMuted;
    QJsonDocument jsonDoc(cmd);
    mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
    
    if (mDictationMuted) {
        mAutoAppendLog->append("<span style='color:#f39c12;'>[DICTATION]</span> Muted");
        if (mDictating) {
            mFullStatusText = tr("Dictation muted");
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet("QPushButton { color: #f39c12; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
        }
    } else {
        mAutoAppendLog->append("<span style='color:#f39c12;'>[DICTATION]</span> Unmuted");
        if (mDictating) {
            mFullStatusText = tr("Listening...");
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet("QPushButton { color: #ff4444; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
        }
    }
}

void AiAssistWidget::submitAppendForBlock(const QString& prompt, bool isAuto) {
    if (prompt.isEmpty()) return;

    if (!hasApiKeyForCurrentModel()) {
        QMessageBox::warning(this, tr("Missing API Key"), tr("No API key found for the selected model/provider. Please configure it in the API settings."));
        return;
    }

    qDebug() << "[AutoAppend] submitAppendForBlock called"
             << "| isAuto:" << isAuto
             << "| prompt:" << prompt.left(80)
             << "| mDaemonBusy:" << mDaemonBusy;

    // runBackendCommand will internally check and set mDaemonBusy = true
    // We just set the UI text here beforehand so it overrides the default "Processing..."
    mFullStatusText = isAuto ? tr("Auto appending...") : tr("Processing...");
    mStatusBtn->setText(mFullStatusText);

    if (isAuto) {
        mAutoAppendLog->append(QString("<span style='color:#f39c12;'>[SENDING]</span> Submitting to LLM: <span style='color:#ddd;'>%1</span>")
            .arg(prompt.left(100).toHtmlEscaped()));
            
        Document* doc = Main::instance()->documentManager()->activeDocument();
        if (doc) {
            QString docText = doc->textDocument()->toPlainText();
            if (!docText.contains("History.clear.start;")) {
                QTextCursor cursor(doc->textDocument());
                cursor.movePosition(QTextCursor::Start);
                QString startCode = "History.clear.start;";
                cursor.insertText(startCode + "\n\n");
                Main::evaluateCode(startCode);

                cursor.movePosition(QTextCursor::End);
                QString timestamp = QDateTime::currentDateTime().toString("yyyy-MM-dd_HH-mm-ss");
                QString endCode = QString("\n\n//History.end;\n//History.saveStory(\"C:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/sc-files/session-recordings/%1.scd\");\n").arg(timestamp);
                cursor.insertText(endCode);
            }
        }
    }

    const QString usedModel = currentModelKey();
    QJsonObject data = basePayload();
    data["prompt"] = prompt;
    data["composition_state"] = mCompositionState;
    data["use_kb"] = mAppendUseKb->isChecked();
    data["model"] = usedModel;
    data["sys_msgs"] = QJsonArray::fromStringList(mAppendSysMsgs);

    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
    const QString previewHeader = PromptNavBar::formatHeaderComment(QStringLiteral("append"), previewIdx, prompt, usedModel);
    beginStreamTarget(StreamTarget::Code, nullptr, previewHeader, true);

    runBackendCommand("append", data, [this, prompt, isAuto, usedModel](const QJsonObject& result) {
        // Insert appended code into the active document
        QString code = result["code"].toString();
        qDebug() << "[AutoAppend] append callback received"
                 << "| hasCode:" << !code.isEmpty()
                 << "| codeLen:" << code.length();

        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
                const QString headerLine = PromptNavBar::formatHeaderComment(QStringLiteral("append"), navIdx, prompt, usedModel);
                const QString blockWithHeader = headerLine + QStringLiteral("\n") + code.trimmed();
                int blockLen = 0;
                int codeStartPos = commitStreamedCodeBlock(doc, blockWithHeader, true, blockLen);
                registerPromptNavBlock(doc, QStringLiteral("append"), prompt, codeStartPos, blockWithHeader, usedModel);

                // --- Generate commented-out volume reduction lines ---
                // Extract Ndef names from the generated code: matches Ndef(\name, ...)
                // which indicates a new Ndef definition (not .set/.xset/.clear calls)
                QRegularExpression ndefRx("Ndef\\(\\s*\\\\(\\w+)\\s*,");
                QRegularExpressionMatchIterator it = ndefRx.globalMatch(code);
                QStringList ndefNames;
                while (it.hasNext()) {
                    QRegularExpressionMatch match = it.next();
                    QString name = match.captured(1);
                    if (!ndefNames.contains(name))
                        ndefNames.append(name);
                }
                if (!ndefNames.isEmpty()) {
                    QString quietLines = "// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---\n";
                    for (const QString& name : ndefNames) {
                        quietLines += QString("//Ndef(\\%1).set(\\amp, 0.03);\n").arg(name);
                    }
                    quietLines += "\n";

                    // Insert after the code block
                    QTextCursor endCursor(doc->textDocument());
                    QString updatedText = doc->textDocument()->toPlainText();
                    int quietIdx = updatedText.lastIndexOf("//History.end;");
                    if (quietIdx != -1) {
                        endCursor.setPosition(quietIdx);
                        endCursor.insertText(quietLines);
                    } else {
                        endCursor.movePosition(QTextCursor::End);
                        endCursor.insertText(quietLines);
                    }
                }

                if (mAutoExecuteCheck->isChecked()) {
                    evaluateCodeBlocks(code);
                    emit xAppendEvaluated(QStringLiteral("append"), navIdx, code);
                    mFullStatusText = tr("Block appended and auto-evaluated");
                } else {
                    emit xAppendEvaluated(QStringLiteral("append"), navIdx, code);
                    mFullStatusText = tr("Block appended");
                }
                if (isAuto) {
                    mAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[OK]</span> Code inserted (%1 chars)%2")
                        .arg(code.length())
                        .arg(mAutoExecuteCheck->isChecked() ? " + auto-evaluated" : ""));
                }
            } else {
                clearActiveStreamPreview();
                qDebug() << "[AutoAppend] WARNING: no active document to insert code into";
                if (isAuto) {
                    mAutoAppendLog->append("<span style='color:#e74c3c;'>[ERROR]</span> No active document");
                }
            }
        } else {
            clearActiveStreamPreview();
            qDebug() << "[AutoAppend] WARNING: empty code in response";
            if (isAuto) {
                mAutoAppendLog->append("<span style='color:#e74c3c;'>[WARN]</span> LLM returned empty code");
            }
        }
        mStatusBtn->setText(mFullStatusText);
        
        mRagFallbackCode = result["rag_fallback"].toString();
        if (mAutoExecuteCheck->isChecked() && !code.trimmed().isEmpty()) {
            mPendingAppendRagCode = code;
            mPendingAppendRagPrompt = prompt;
            mWaitingForErrorCheck = true;
            mErrorCheckTimer->start(250);
            // We wait to process the next block until the error check clears
        } else {
            if (!code.trimmed().isEmpty()) {
                mRagVerifyQueue.enqueue({ code, prompt, QStringLiteral("append"), false });
            }
            // Drain next queued block if any
            processAppendQueue();
            processXAppendQueue();
            processRagVerifyQueue();
        }
    });
}

void AiAssistWidget::processAppendQueue() {
    if (mAppendQueue.isEmpty()) {
        qDebug() << "[AutoAppend] processAppendQueue: queue empty, nothing to do";
        return;
    }
    if (mDaemonBusy) {
        qDebug() << "[AutoAppend] processAppendQueue: daemon busy, will retry when free"
                 << "| queued:" << mAppendQueue.size();
        mAutoAppendLog->append(QString("<span style='color:#888;'>[WAIT]</span> Daemon busy, %1 block(s) queued")
            .arg(mAppendQueue.size()));
        return;
    }
    if (!mDaemonReady) {
        qDebug() << "[AutoAppend] processAppendQueue: daemon not ready";
        return;
    }

    // Dequeue one block at a time — each dictation block gets its own LLM call.
    // After the callback fires, processAppendQueue() is called again to drain the next.
    QString block = mAppendQueue.dequeue();
    qDebug() << "[AutoAppend] Dequeued block, remaining:" << mAppendQueue.size()
             << "| block:" << block.left(80);
    submitAppendForBlock(block, true);
}

void AiAssistWidget::onDictateToggled() {
    if (!mDaemonProcess || !mDaemonReady) {
        QMessageBox::warning(this, tr("Not Ready"),
                             tr("The AI daemon is not ready yet. Please wait."));
        mDictateBtn->setChecked(false);
        mDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
        return;
    }

    if (!mDictating && !hasApiKeyForCurrentModel()) {
        QMessageBox::warning(this, tr("Missing API Key"), tr("No API key found for the selected model/provider. Please configure it in the API settings before starting dictation."));
        mDictateBtn->setChecked(false);
        mDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
        return;
    }

    if (!mDictating) {
        // Start dictation (pin routing to Append tab so switching tabs never drops prompts)
        mDictating = true;
        mDictationTargetIsXAppend = false;
        if (mXDictateBtn && !mXDictateBtn->isChecked()) {
            QSignalBlocker b(mXDictateBtn);
            mXDictateBtn->setChecked(true);
        }
        mDictLangCombo->setEnabled(false);
        mDictModelCombo->setEnabled(false);
        if (mXDictLangCombo) mXDictLangCombo->setEnabled(false);
        if (mXDictModelCombo) mXDictModelCombo->setEnabled(false);
        if (mDictMicCombo) mDictMicCombo->setEnabled(false);
        if (mDictMicRefreshBtn) mDictMicRefreshBtn->setEnabled(false);
        if (mXDictMicCombo) mXDictMicCombo->setEnabled(false);
        if (mXDictMicRefreshBtn) mXDictMicRefreshBtn->setEnabled(false);
        mFullStatusText = tr("Starting dictation...");
        mStatusBtn->setText(mFullStatusText);
        if (!mDictationModelLoaded) {
            mDictationLoading = true;
            updateBootLoadingState(tr("Loading STT Whisper model..."));
        }

        // Debug: check daemon process state before writing
        qDebug() << "[AutoAppend] Dictation START requested"
                 << "| autoAppend:" << mAutoAppendCheck->isChecked()
                 << "| daemonState:" << mDaemonProcess->state()
                 << "| daemonPid:" << mDaemonProcess->processId();
        mAutoAppendLog->append("<span style='color:#5dade2;'>[DICTATION]</span> Started");
        // Ensure performer's voice is audible through the sound system as they speak into STT
        if (mXVoiceOutBtn && !mXVoiceOutBtn->isChecked()) {
            mXVoiceOutBtn->blockSignals(true);
            mXVoiceOutBtn->setChecked(true);
            mXVoiceOutBtn->setText(tr("Voice Out: ON"));
            mXVoiceOutBtn->blockSignals(false);
            emit performerVoiceEnabledRequested(true);
            mAutoAppendLog->append("<span style='color:#48c9b0;'>[VOICE OUT]</span> Live microphone routed to sound system (toggle 'Voice Out' to mute)");
        }

        if (!mDictationModelLoaded && !mDictationLoadingDialog) {
            mDictationLoadingDialog = new QProgressDialog(tr("Starting microphone... Please wait."), QString(), 0, 0, this);
            mDictationLoadingDialog->setWindowTitle(tr("Voice Dictation"));
            mDictationLoadingDialog->setWindowModality(Qt::WindowModal);
            mDictationLoadingDialog->setCancelButton(nullptr);
            mDictationLoadingDialog->show();
        }

        QJsonObject cmd;
        cmd["command"] = QStringLiteral("start_dictation");
        cmd["model"] = mDictModelCombo->currentData().toString();
        cmd["language"] = mDictLangCombo->currentData().toString();
        if (Document* doc = Main::instance()->documentManager()->activeDocument()) {
            if (!doc->filePath().isEmpty())
                cmd["active_file"] = doc->filePath();
        }
        if (mDictMicCombo) {
            int micIdx = mDictMicCombo->currentData().toInt();
            if (micIdx >= 0)
                cmd["input_device_index"] = micIdx;
        }
        if (mDictNrCombo) {
            cmd["noise_reduction"] = mDictNrCombo->currentData().toString();
        }
        QJsonDocument jsonDoc(cmd);
        QByteArray payload = jsonDoc.toJson(QJsonDocument::Compact) + "\n";
        qint64 written = mDaemonProcess->write(payload);
        qDebug() << "[AutoAppend] Wrote start_dictation to stdin:" << written << "bytes of" << payload.size();
    } else {
        // Stop dictation
        mDictating = false;
        clearLiveDictationPreview();
        if (mXDictateBtn && mXDictateBtn->isChecked()) {
            QSignalBlocker b(mXDictateBtn);
            mXDictateBtn->setChecked(false);
        }
        if (mXDictateMuteBtn && mXDictateMuteBtn->isChecked()) {
            QSignalBlocker b(mXDictateMuteBtn);
            mXDictateMuteBtn->setChecked(false);
        }
        mDictLangCombo->setEnabled(true);
        mDictModelCombo->setEnabled(true);
        if (mXDictLangCombo) mXDictLangCombo->setEnabled(true);
        if (mXDictModelCombo) mXDictModelCombo->setEnabled(true);
        if (mDictMicCombo) mDictMicCombo->setEnabled(true);
        if (mDictMicRefreshBtn) mDictMicRefreshBtn->setEnabled(true);
        if (mXDictMicCombo) mXDictMicCombo->setEnabled(true);
        if (mXDictMicRefreshBtn) mXDictMicRefreshBtn->setEnabled(true);
        mFullStatusText = tr("Stopping dictation...");
        mStatusBtn->setText(mFullStatusText);
        qDebug() << "[AutoAppend] Dictation STOP requested";
        mAutoAppendLog->append("<span style='color:#5dade2;'>[DICTATION]</span> Stopped");

        mDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
        mAppendQueue.clear();

        QJsonObject cmd;
        cmd["command"] = QStringLiteral("stop_dictation");
        QJsonDocument jsonDoc(cmd);
        mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
    }
}

// --- Cross-Append tab handlers ---

void AiAssistWidget::initXModeModelOverrides() {
    for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                 QStringLiteral("design"), QStringLiteral("generate") }) {
        if (!mXModeModelOverrides.contains(mode)) {
            mXModeModelOverrides.insert(mode, XModeModelOverride());
        }
    }
}

QString AiAssistWidget::currentXAppendMode() const {
    if (mXComposeRadio && mXComposeRadio->isChecked()) return QStringLiteral("compose");
    if (mXDesignRadio && mXDesignRadio->isChecked()) return QStringLiteral("design");
    if (mXGenerateRadio && mXGenerateRadio->isChecked()) return QStringLiteral("generate");
    return QStringLiteral("append");
}

void AiAssistWidget::selectXAppendModeRadio(const QString& mode) {
    if (mode == QLatin1String("compose") && mXComposeRadio) {
        mXComposeRadio->setChecked(true);
    } else if (mode == QLatin1String("design") && mXDesignRadio) {
        mXDesignRadio->setChecked(true);
    } else if (mode == QLatin1String("generate") && mXGenerateRadio) {
        mXGenerateRadio->setChecked(true);
    } else if (mXAppendRadio) {
        mXAppendRadio->setChecked(true);
    }
}

QString AiAssistWidget::effectiveXAppendModelKey(const QString& mode) const {
    if (mXModeModelOverrides.contains(mode)) {
        const XModeModelOverride& ov = mXModeModelOverrides[mode];
        if (ov.activeSlot == 0 && !ov.fastModel.trimmed().isEmpty()) {
            return QStringLiteral("openrouter:") + ov.fastModel.trimmed();
        }
        if (ov.activeSlot == 1 && !ov.betterModel.trimmed().isEmpty()) {
            return QStringLiteral("openrouter:") + ov.betterModel.trimmed();
        }
    }
    return currentModelKey();
}

QWidget* AiAssistWidget::createXModeModelCell(const QString& mode) {
    QWidget* cell = new QWidget;
    QHBoxLayout* h = new QHBoxLayout(cell);
    h->setContentsMargins(0, 0, 0, 0);
    h->setSpacing(2);

    const QString fastStyle =
        "QPushButton { padding: 1px 4px; font-size: 10px; border: 1px solid #555; border-radius: 3px; }"
        "QPushButton:checked { background-color: #2980b9; color: white; border-color: #3498db; font-weight: bold; }";
    const QString betterStyle =
        "QPushButton { padding: 1px 4px; font-size: 10px; border: 1px solid #555; border-radius: 3px; }"
        "QPushButton:checked { background-color: #8e44ad; color: white; border-color: #a569bd; font-weight: bold; }";
    const QString cfgStyle =
        "QPushButton { padding: 1px 3px; font-size: 10px; border: 1px solid #555; border-radius: 3px; }";

    QPushButton* fastBtn = new QPushButton(tr("Fast"));
    fastBtn->setCheckable(true);
    fastBtn->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
    fastBtn->setStyleSheet(fastStyle);
    connect(fastBtn, &QPushButton::clicked, this, [this, mode]() {
        onXModeModelSlotClicked(mode, 0);
    });
    h->addWidget(fastBtn);

    QPushButton* betterBtn = new QPushButton(tr("Better"));
    betterBtn->setCheckable(true);
    betterBtn->setSizePolicy(QSizePolicy::Expanding, QSizePolicy::Fixed);
    betterBtn->setStyleSheet(betterStyle);
    connect(betterBtn, &QPushButton::clicked, this, [this, mode]() {
        onXModeModelSlotClicked(mode, 1);
    });
    h->addWidget(betterBtn);

    QPushButton* configBtn = new QPushButton(QStringLiteral("..."));
    configBtn->setFixedWidth(22);
    configBtn->setStyleSheet(cfgStyle);
    configBtn->setToolTip(tr("Configure Fast and Better OpenRouter models for %1 mode").arg(xModeLabel(mode)));
    connect(configBtn, &QPushButton::clicked, this, [this, mode]() {
        onXModeModelConfigClicked(mode);
    });
    h->addWidget(configBtn);

    XModeModelOverride& ov = mXModeModelOverrides[mode];
    ov.fastBtn = fastBtn;
    ov.betterBtn = betterBtn;
    ov.configBtn = configBtn;
    return cell;
}

void AiAssistWidget::onXModeModelSlotClicked(const QString& mode, int slot) {
    if (!mXModeModelOverrides.contains(mode)) return;
    selectXAppendModeRadio(mode);
    XModeModelOverride& ov = mXModeModelOverrides[mode];
    ov.activeSlot = (ov.activeSlot == slot) ? -1 : slot;
    updateXModeModelUi(mode);
    syncXPresetComboToCurrentModes();
    saveOpenRouterDefaults();
}

void AiAssistWidget::onXModeModelConfigClicked(const QString& mode) {
    if (!mXModeModelOverrides.contains(mode)) return;

    auto openDialog = [this, mode]() {
        XModeModelOverride& ov = mXModeModelOverrides[mode];
        OpenRouterDefaultsDialog dlg(
            mOpenRouterModels,
            ov.fastModel,
            ov.betterModel,
            this,
            tr("OpenRouter Models — X-Append %1").arg(xModeLabel(mode)),
            tr("Choose the OpenRouter models for %1 mode's Fast and Better override slots (overrides the global top-menu model when selected):").arg(xModeLabel(mode)));
        if (dlg.exec() == QDialog::Accepted) {
            const QString newFast = dlg.fastModelId();
            const QString newBetter = dlg.betterModelId();
            if (!newFast.isEmpty()) ov.fastModel = newFast;
            if (!newBetter.isEmpty()) ov.betterModel = newBetter;
            updateXModeModelUi(mode);
            syncXPresetComboToCurrentModes();
            saveOpenRouterDefaults();

            mFullStatusText = tr("Saved %1 OR overrides (Fast: %2, Better: %3)")
                                  .arg(xModeLabel(mode), ov.fastModel, ov.betterModel);
            mStatusBtn->setText(mFullStatusText.left(45) + (mFullStatusText.length() > 45 ? "..." : ""));
        }
    };

    if (mOpenRouterModels.isEmpty()) {
        mFullStatusText = "Fetching OpenRouter models...";
        mStatusBtn->setText(mFullStatusText);
        runBackendCommand("list_openrouter_models", QJsonObject(), [this, openDialog](const QJsonObject& result) {
            if (result.contains("error") && !result["error"].toString().isEmpty()) {
                mFullStatusText = "OpenRouter: " + result["error"].toString();
                mStatusBtn->setText(mFullStatusText.left(30) + (mFullStatusText.length() > 30 ? "..." : ""));
            } else {
                populateOpenRouterCombo(result["models"].toArray());
            }
            openDialog();
        });
    } else {
        openDialog();
    }
}

void AiAssistWidget::updateXModeModelUi(const QString& mode) {
    if (!mXModeModelOverrides.contains(mode)) return;
    const XModeModelOverride& ov = mXModeModelOverrides[mode];

    if (ov.fastBtn) {
        ov.fastBtn->blockSignals(true);
        ov.fastBtn->setChecked(ov.activeSlot == 0);
        ov.fastBtn->blockSignals(false);
        ov.fastBtn->setToolTip(
            tr("%1 Fast override: openrouter:%2\nClick to toggle overriding the top-menu model (click again to return to Global).")
                .arg(xModeLabel(mode), ov.fastModel));
    }
    if (ov.betterBtn) {
        ov.betterBtn->blockSignals(true);
        ov.betterBtn->setChecked(ov.activeSlot == 1);
        ov.betterBtn->blockSignals(false);
        ov.betterBtn->setToolTip(
            tr("%1 Better override: openrouter:%2\nClick to toggle overriding the top-menu model (click again to return to Global).")
                .arg(xModeLabel(mode), ov.betterModel));
    }
    if (ov.statusBtn) {
        if (ov.activeSlot == 0) {
            ov.statusBtn->setText(shortOpenRouterModelName(ov.fastModel));
            ov.statusBtn->setStyleSheet("QPushButton { color: #5dade2; font-size: 9px; font-weight: bold; padding: 0px; border: none; }");
            ov.statusBtn->setToolTip(tr("%1 mode override active: openrouter:%2\nClick to configure Fast/Better models.")
                .arg(xModeLabel(mode), ov.fastModel));
        } else if (ov.activeSlot == 1) {
            ov.statusBtn->setText(shortOpenRouterModelName(ov.betterModel));
            ov.statusBtn->setStyleSheet("QPushButton { color: #bb8fce; font-size: 9px; font-weight: bold; padding: 0px; border: none; }");
            ov.statusBtn->setToolTip(tr("%1 mode override active: openrouter:%2\nClick to configure Fast/Better models.")
                .arg(xModeLabel(mode), ov.betterModel));
        } else {
            ov.statusBtn->setText(tr("Global"));
            ov.statusBtn->setStyleSheet("QPushButton { color: #7f8c8d; font-size: 9px; padding: 0px; border: none; }");
            ov.statusBtn->setToolTip(tr("%1 mode uses the global top-menu model.\nFast: %2\nBetter: %3\nClick to configure.")
                .arg(xModeLabel(mode), ov.fastModel, ov.betterModel));
        }
    }
}

void AiAssistWidget::updateAllXModeModelUi() {
    for (const QString& mode : mXModeModelOverrides.keys()) {
        updateXModeModelUi(mode);
    }
}

QList<AiAssistWidget::XAppendPreset> AiAssistWidget::builtInXAppendPresets() {
    auto makePreset = [](const QString& name,
                         const QString& desc,
                         bool leanPrompt,
                         bool useKb,
                         const QString& appF, const QString& appB, int appS,
                         const QString& cmpF, const QString& cmpB, int cmpS,
                         const QString& desF, const QString& desB, int desS,
                         const QString& genF, const QString& genB, int genS) {
        XAppendPreset p;
        p.name = name;
        p.description = desc;
        p.leanPrompt = leanPrompt;
        p.useKb = useKb;
        p.modes.insert(QStringLiteral("append"),   { appF, appB, appS });
        p.modes.insert(QStringLiteral("compose"),  { cmpF, cmpB, cmpS });
        p.modes.insert(QStringLiteral("design"),   { desF, desB, desS });
        p.modes.insert(QStringLiteral("generate"), { genF, genB, genS });
        return p;
    };

    return {
        makePreset(
            QStringLiteral("Budget"),
            QStringLiteral("Ultra-low-cost reliable mix (~$0.09/25 prompts): GLM-5.3 Flash (Append/Compose), Haiku 5.5 (Design), MiniMax M3.1 Flash (Generate)"),
            false, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("google/gemini-4-carbon"), 0,
            QStringLiteral("anthropic/claude-haiku-5.5"), QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("google/gemini-4-carbon"), 0
        ),
        makePreset(
            QStringLiteral("Budget (Lean)"),
            QStringLiteral("Lean-prompt Budget mix: single-step lean prompts with ultra-low-cost models and KB"),
            true, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("google/gemini-4-carbon"), 0,
            QStringLiteral("anthropic/claude-haiku-5.5"), QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("google/gemini-4-carbon"), 0
        ),
        makePreset(
            QStringLiteral("Balanced"),
            QStringLiteral("Best quality/audacity per dollar (~$0.40/25 prompts): GLM-5.3 Flash (Append), Gemini 3.8 Flash (Compose), GPT-6.1 Sol (Design), MiniMax M3.1 Flash (Generate)"),
            false, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("google/gemini-4-carbon"), 0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("google/gemini-4-carbon"), 0
        ),
        makePreset(
            QStringLiteral("Balanced (Lean)"),
            QStringLiteral("Lean-prompt Balanced mix: single-step lean prompts with KB context"),
            true, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("google/gemini-4-carbon"), 0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("google/gemini-4-carbon"), 0
        ),
        makePreset(
            QStringLiteral("Balanced (No KB)"),
            QStringLiteral("Balanced mix without RAG KB context (standard multi-step prompts)"),
            false, false,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("google/gemini-4-carbon"), 0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("google/gemini-4-carbon"), 0
        ),
        makePreset(
            QStringLiteral("Balanced (Lean, No KB)"),
            QStringLiteral("Lean-prompt Balanced mix without RAG KB context"),
            true, false,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("google/gemini-4-carbon"), 0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("google/gemini-4-carbon"), 0
        ),
        makePreset(
            QStringLiteral("Audacious"),
            QStringLiteral("Peak musical audacity & UGen variety (~$1.46/25 prompts): GPT-6.1 Sol (Append/Design) & Gemini 4 Carbon (Compose/Generate)"),
            false, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"), 1,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("anthropic/claude-sonnet-5.5"), 1
        ),
        makePreset(
            QStringLiteral("Audacious (Lean)"),
            QStringLiteral("Lean-prompt Audacious mix: single-step lean prompts with flagship models and KB"),
            true, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"), 1,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("openai/gpt-6.1-sol"),    1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("anthropic/claude-sonnet-5.5"), 1
        ),
        makePreset(
            QStringLiteral("Audacious Lean V2"),
            QStringLiteral("Speed+Quality ZDR Audacious Lean V2 (~28s avg, <= GPT-6.1 Sol in every mode): GPT-6.1 Sol (Append 5.75/19s & Generate 4.83/42s), Claude Opus 5.5 (Compose 5.92/24s), Kimi K3.1 Pro (Design 5.67/28s, 28 ZDR EPs)"),
            true, true,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("openai/gpt-6.1-sol"),        1,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("anthropic/claude-opus-5.5"), 1,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("moonshotai/kimi-k3.1-pro"),  1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("openai/gpt-6.1-sol"),        1
        ),
        makePreset(
            QStringLiteral("Speed / Live"),
            QStringLiteral("Fastest response & 100% 1st-pass (~10s/prompt, ~$0.33/25 prompts): MiniMax M3.1 Flash (Append/Generate), GLM-5.3 Flash (Compose), Claude Sonnet 5.5 (Design)"),
            false, true,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("anthropic/claude-sonnet-5.5"), 0,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("anthropic/claude-sonnet-5.5"), 0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("anthropic/claude-sonnet-5.5"), 1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("anthropic/claude-sonnet-5.5"), 0
        ),
        makePreset(
            QStringLiteral("Speed / Live (Lean)"),
            QStringLiteral("Lean-prompt Speed / Live mix: single-step lean prompts for minimum latency"),
            true, true,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("anthropic/claude-sonnet-5.5"), 0,
            QStringLiteral("z-ai/glm-5.3-flash"),         QStringLiteral("anthropic/claude-sonnet-5.5"), 0,
            QStringLiteral("google/gemini-3.8-flash"),    QStringLiteral("anthropic/claude-sonnet-5.5"), 1,
            QStringLiteral("minimax/minimax-m3.1-flash"), QStringLiteral("anthropic/claude-sonnet-5.5"), 0
        )
    };
}

void AiAssistWidget::initDefaultXAppendPresets() {
    mXAppendPresets = builtInXAppendPresets();
    if (mActiveXPresetName.isEmpty()) {
        mActiveXPresetName = QStringLiteral("Audacious (Lean)");
    }
}

QJsonObject AiAssistWidget::captureCurrentXModesJson() const {
    QJsonObject out;
    for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                 QStringLiteral("design"), QStringLiteral("generate") }) {
        const XModeModelOverride ov = mXModeModelOverrides.value(mode);
        QJsonObject mObj;
        mObj["fast_model"] = ov.fastModel;
        mObj["better_model"] = ov.betterModel;
        mObj["active_slot"] = ov.activeSlot;
        out[mode] = mObj;
    }
    return out;
}

void AiAssistWidget::refreshXPresetCombo() {
    if (!mXPresetCombo) return;
    mXPresetCombo->blockSignals(true);
    mXPresetCombo->clear();

    auto presetTooltip = [](const XAppendPreset& p) {
        QStringList lines;
        if (!p.description.isEmpty()) lines << p.description;
        for (const QString& m : { QStringLiteral("append"), QStringLiteral("compose"),
                                  QStringLiteral("design"), QStringLiteral("generate") }) {
            const XAppendPresetModeConfig cfg = p.modes.value(m);
            const QString slotStr = (cfg.activeSlot == 0) ? QStringLiteral("Fast: ") + cfg.fastModel
                                  : (cfg.activeSlot == 1) ? QStringLiteral("Better: ") + cfg.betterModel
                                                          : QStringLiteral("Global");
            lines << QString("%1 -> %2").arg(xModeLabel(m), slotStr);
        }
        return lines.join(QStringLiteral("\n"));
    };

    int selectedIdx = -1;
    for (int i = 0; i < mXAppendPresets.size(); ++i) {
        const XAppendPreset& p = mXAppendPresets[i];
        mXPresetCombo->addItem(p.name, p.name);
        mXPresetCombo->setItemData(i, presetTooltip(p), Qt::ToolTipRole);
        if (!mActiveXPresetName.isEmpty() && p.name == mActiveXPresetName) {
            selectedIdx = i;
        }
    }

    if (selectedIdx < 0) {
        mXPresetCombo->addItem(tr("Custom (unsaved)"), QString());
        selectedIdx = mXPresetCombo->count() - 1;
        mXPresetCombo->setItemData(selectedIdx, tr("Current 4-mode selection differs from saved presets. Click New... to save it."), Qt::ToolTipRole);
    }

    mXPresetCombo->setCurrentIndex(selectedIdx);
    mXPresetCombo->setToolTip(mXPresetCombo->itemData(selectedIdx, Qt::ToolTipRole).toString());
    mXPresetCombo->blockSignals(false);

    const bool hasSelectedPreset = !mActiveXPresetName.isEmpty() && !mXPresetCombo->currentData().toString().isEmpty();
    if (mXPresetEditBtn) mXPresetEditBtn->setEnabled(hasSelectedPreset);
    if (mXPresetDeleteBtn) mXPresetDeleteBtn->setEnabled(hasSelectedPreset);
}

void AiAssistWidget::syncXPresetComboToCurrentModes() {
    const bool wantLean = mXLeanPromptCheck ? mXLeanPromptCheck->isChecked() : false;
    const bool wantKb = mXUseKbCheck ? mXUseKbCheck->isChecked() : true;
    auto matchesPreset = [this, wantLean, wantKb](const XAppendPreset& p) {
        if (p.leanPrompt != wantLean || p.useKb != wantKb) {
            return false;
        }
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            const XModeModelOverride ov = mXModeModelOverrides.value(mode);
            const XAppendPresetModeConfig cfg = p.modes.value(mode);
            if (ov.fastModel.trimmed() != cfg.fastModel.trimmed()
                || ov.betterModel.trimmed() != cfg.betterModel.trimmed()
                || ov.activeSlot != cfg.activeSlot) {
                return false;
            }
        }
        return true;
    };

    QString matched;
    if (!mActiveXPresetName.isEmpty()) {
        for (const XAppendPreset& p : mXAppendPresets) {
            if (p.name == mActiveXPresetName && matchesPreset(p)) {
                matched = p.name;
                break;
            }
        }
    }
    if (matched.isEmpty()) {
        for (const XAppendPreset& p : mXAppendPresets) {
            if (matchesPreset(p)) {
                matched = p.name;
                break;
            }
        }
    }
    mActiveXPresetName = matched;
    refreshXPresetCombo();
}

void AiAssistWidget::applyXAppendPreset(const QString& presetName, bool logChange, bool saveDefaults) {
    int foundIdx = -1;
    for (int i = 0; i < mXAppendPresets.size(); ++i) {
        if (mXAppendPresets[i].name == presetName) {
            foundIdx = i;
            break;
        }
    }
    if (foundIdx < 0) return;

    const XAppendPreset& preset = mXAppendPresets[foundIdx];
    QStringList summaryParts;
    for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                 QStringLiteral("design"), QStringLiteral("generate") }) {
        const XAppendPresetModeConfig cfg = preset.modes.value(mode);
        XModeModelOverride& ov = mXModeModelOverrides[mode];
        if (!cfg.fastModel.trimmed().isEmpty()) ov.fastModel = cfg.fastModel.trimmed();
        if (!cfg.betterModel.trimmed().isEmpty()) ov.betterModel = cfg.betterModel.trimmed();
        ov.activeSlot = (cfg.activeSlot == 0 || cfg.activeSlot == 1) ? cfg.activeSlot : -1;

        const QString activeStr = (ov.activeSlot == 0) ? shortOpenRouterModelName(ov.fastModel)
                                : (ov.activeSlot == 1) ? shortOpenRouterModelName(ov.betterModel)
                                                       : QStringLiteral("Global");
        summaryParts << QString("%1=%2").arg(xModeLabel(mode), activeStr);
    }

    mActiveXPresetName = preset.name;
    if (mXLeanPromptCheck) {
        mXLeanPromptCheck->blockSignals(true);
        mXLeanPromptCheck->setChecked(preset.leanPrompt);
        mXLeanPromptCheck->blockSignals(false);
    }
    if (mXUseKbCheck) {
        mXUseKbCheck->blockSignals(true);
        mXUseKbCheck->setChecked(preset.useKb);
        mXUseKbCheck->blockSignals(false);
    }
    updateAllXModeModelUi();
    refreshXPresetCombo();
    if (saveDefaults) {
        saveOpenRouterDefaults();
    }

    if (mStatusBtn) {
        mFullStatusText = tr("Applied X-Append preset '%1': %2").arg(preset.name, summaryParts.join(", "));
        mStatusBtn->setText(mFullStatusText.left(45) + (mFullStatusText.length() > 45 ? "..." : ""));
    }
    if (logChange && mXAutoAppendLog) {
        mXAutoAppendLog->append(
            QString("<span style='color:#1abc9c;'>[PRESET]</span> <b>%1</b> &rarr; %2")
                .arg(preset.name.toHtmlEscaped(), summaryParts.join(" | ").toHtmlEscaped()));
    }
}

void AiAssistWidget::onXCheckboxPresetSync() {
    const bool wantLean = mXLeanPromptCheck ? mXLeanPromptCheck->isChecked() : false;
    const bool wantKb = mXUseKbCheck ? mXUseKbCheck->isChecked() : true;

    auto baseNameOf = [](QString name) {
        for (const QString& suffix : { QStringLiteral(" (Lean, No KB)"),
                                       QStringLiteral(" (Lean)"),
                                       QStringLiteral(" (No KB)") }) {
            if (name.endsWith(suffix, Qt::CaseInsensitive)) {
                name.chop(suffix.length());
                break;
            }
        }
        return name.trimmed();
    };

    const QString curBase = baseNameOf(mActiveXPresetName);
    QString targetName;
    if (!curBase.isEmpty()) {
        for (const XAppendPreset& p : mXAppendPresets) {
            if (baseNameOf(p.name).compare(curBase, Qt::CaseInsensitive) == 0
                && p.leanPrompt == wantLean
                && p.useKb == wantKb) {
                targetName = p.name;
                break;
            }
        }
    }
    if (targetName.isEmpty()) {
        for (const XAppendPreset& p : mXAppendPresets) {
            if (p.leanPrompt == wantLean && p.useKb == wantKb
                && baseNameOf(p.name).compare(QStringLiteral("Audacious"), Qt::CaseInsensitive) == 0) {
                targetName = p.name;
                break;
            }
        }
    }
    if (targetName.isEmpty()) {
        for (const XAppendPreset& p : mXAppendPresets) {
            if (p.leanPrompt == wantLean && p.useKb == wantKb) {
                targetName = p.name;
                break;
            }
        }
    }

    if (!targetName.isEmpty()) {
        applyXAppendPreset(targetName, /*logChange=*/true, /*saveDefaults=*/true);
    } else {
        syncXPresetComboToCurrentModes();
    }
}

void AiAssistWidget::onXPresetComboActivated(int index) {
    if (!mXPresetCombo || index < 0) return;
    const QString name = mXPresetCombo->itemData(index).toString().trimmed();
    if (name.isEmpty()) return;
    applyXAppendPreset(name, /*logChange=*/true, /*saveDefaults=*/true);
}

void AiAssistWidget::onXPresetNewClicked() {
    auto openDialog = [this]() {
        const QJsonObject captured = captureCurrentXModesJson();
        XAppendPresetDialog dlg(
            mOpenRouterModels,
            QString(),
            QString(),
            captured,
            captured,
            /*isNew=*/true,
            this);
        const int rc = dlg.exec();
        if (rc == XAppendPresetDialog::RestoreBuiltInsResult) {
            const QList<XAppendPreset> defaults = builtInXAppendPresets();
            for (const XAppendPreset& def : defaults) {
                bool replaced = false;
                for (int i = 0; i < mXAppendPresets.size(); ++i) {
                    if (mXAppendPresets[i].name == def.name) {
                        mXAppendPresets[i] = def;
                        replaced = true;
                        break;
                    }
                }
                if (!replaced) mXAppendPresets.append(def);
            }
            applyXAppendPreset(QStringLiteral("Audacious (Lean)"), /*logChange=*/true, /*saveDefaults=*/true);
            return;
        }
        if (rc != QDialog::Accepted) return;

        const QString name = dlg.presetName();
        int existingIdx = -1;
        for (int i = 0; i < mXAppendPresets.size(); ++i) {
            if (mXAppendPresets[i].name.compare(name, Qt::CaseInsensitive) == 0) {
                existingIdx = i;
                break;
            }
        }
        if (existingIdx >= 0) {
            if (QMessageBox::question(
                    this,
                    tr("Overwrite Preset"),
                    tr("A preset named '%1' already exists. Overwrite it?").arg(mXAppendPresets[existingIdx].name),
                    QMessageBox::Yes | QMessageBox::No) != QMessageBox::Yes) {
                return;
            }
        }

        XAppendPreset p;
        p.name = name;
        p.description = dlg.presetDescription();
        p.leanPrompt = mXLeanPromptCheck ? mXLeanPromptCheck->isChecked() : false;
        p.useKb = mXUseKbCheck ? mXUseKbCheck->isChecked() : true;
        const QJsonObject modesJson = dlg.modesJson();
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            const QJsonObject mObj = modesJson.value(mode).toObject();
            XAppendPresetModeConfig cfg;
            cfg.fastModel = mObj.value("fast_model").toString().trimmed();
            cfg.betterModel = mObj.value("better_model").toString().trimmed();
            cfg.activeSlot = mObj.value("active_slot").toInt(0);
            p.modes.insert(mode, cfg);
        }

        if (existingIdx >= 0) {
            mXAppendPresets[existingIdx] = p;
        } else {
            mXAppendPresets.append(p);
        }
        applyXAppendPreset(p.name, /*logChange=*/true, /*saveDefaults=*/true);
    };

    if (mOpenRouterModels.isEmpty()) {
        mFullStatusText = "Fetching OpenRouter models...";
        if (mStatusBtn) mStatusBtn->setText(mFullStatusText);
        runBackendCommand("list_openrouter_models", QJsonObject(), [this, openDialog](const QJsonObject& result) {
            if (!result.contains("error") || result["error"].toString().isEmpty()) {
                populateOpenRouterCombo(result["models"].toArray());
            }
            openDialog();
        });
    } else {
        openDialog();
    }
}

void AiAssistWidget::onXPresetEditClicked() {
    if (mActiveXPresetName.isEmpty()) return;
    int idx = -1;
    for (int i = 0; i < mXAppendPresets.size(); ++i) {
        if (mXAppendPresets[i].name == mActiveXPresetName) {
            idx = i;
            break;
        }
    }
    if (idx < 0) return;

    auto openDialog = [this, idx]() {
        if (idx < 0 || idx >= mXAppendPresets.size()) return;
        const XAppendPreset currentPreset = mXAppendPresets[idx];
        QJsonObject initModes;
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            const XAppendPresetModeConfig cfg = currentPreset.modes.value(mode);
            QJsonObject mObj;
            mObj["fast_model"] = cfg.fastModel;
            mObj["better_model"] = cfg.betterModel;
            mObj["active_slot"] = cfg.activeSlot;
            initModes[mode] = mObj;
        }
        const QJsonObject captured = captureCurrentXModesJson();

        XAppendPresetDialog dlg(
            mOpenRouterModels,
            currentPreset.name,
            currentPreset.description,
            initModes,
            captured,
            /*isNew=*/false,
            this);
        const int rc = dlg.exec();
        if (rc == XAppendPresetDialog::RestoreBuiltInsResult) {
            const QList<XAppendPreset> defaults = builtInXAppendPresets();
            for (const XAppendPreset& def : defaults) {
                bool replaced = false;
                for (int i = 0; i < mXAppendPresets.size(); ++i) {
                    if (mXAppendPresets[i].name == def.name) {
                        mXAppendPresets[i] = def;
                        replaced = true;
                        break;
                    }
                }
                if (!replaced) mXAppendPresets.append(def);
            }
            applyXAppendPreset(QStringLiteral("Audacious (Lean)"), /*logChange=*/true, /*saveDefaults=*/true);
            return;
        }
        if (rc != QDialog::Accepted) return;

        const QString newName = dlg.presetName();
        int dupIdx = -1;
        for (int i = 0; i < mXAppendPresets.size(); ++i) {
            if (i != idx && mXAppendPresets[i].name.compare(newName, Qt::CaseInsensitive) == 0) {
                dupIdx = i;
                break;
            }
        }
        if (dupIdx >= 0) {
            QMessageBox::warning(this, tr("Duplicate Name"),
                                 tr("Another preset named '%1' already exists. Choose a different name.").arg(mXAppendPresets[dupIdx].name));
            return;
        }

        XAppendPreset updated;
        updated.name = newName;
        updated.description = dlg.presetDescription();
        const QJsonObject modesJson = dlg.modesJson();
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") }) {
            const QJsonObject mObj = modesJson.value(mode).toObject();
            XAppendPresetModeConfig cfg;
            cfg.fastModel = mObj.value("fast_model").toString().trimmed();
            cfg.betterModel = mObj.value("better_model").toString().trimmed();
            cfg.activeSlot = mObj.value("active_slot").toInt(0);
            updated.modes.insert(mode, cfg);
        }
        mXAppendPresets[idx] = updated;
        applyXAppendPreset(updated.name, /*logChange=*/true, /*saveDefaults=*/true);
    };

    if (mOpenRouterModels.isEmpty()) {
        mFullStatusText = "Fetching OpenRouter models...";
        if (mStatusBtn) mStatusBtn->setText(mFullStatusText);
        runBackendCommand("list_openrouter_models", QJsonObject(), [this, openDialog](const QJsonObject& result) {
            if (!result.contains("error") || result["error"].toString().isEmpty()) {
                populateOpenRouterCombo(result["models"].toArray());
            }
            openDialog();
        });
    } else {
        openDialog();
    }
}

void AiAssistWidget::onXPresetDeleteClicked() {
    if (mActiveXPresetName.isEmpty()) return;
    int idx = -1;
    for (int i = 0; i < mXAppendPresets.size(); ++i) {
        if (mXAppendPresets[i].name == mActiveXPresetName) {
            idx = i;
            break;
        }
    }
    if (idx < 0) return;

    const QString targetName = mXAppendPresets[idx].name;
    if (QMessageBox::question(
            this,
            tr("Delete X-Append Preset"),
            tr("Delete the preset '%1'?").arg(targetName),
            QMessageBox::Yes | QMessageBox::No) != QMessageBox::Yes) {
        return;
    }

    mXAppendPresets.removeAt(idx);
    mActiveXPresetName.clear();
    if (!mXAppendPresets.isEmpty()) {
        const int nextIdx = qMin(idx, mXAppendPresets.size() - 1);
        applyXAppendPreset(mXAppendPresets[nextIdx].name, /*logChange=*/true, /*saveDefaults=*/true);
    } else {
        refreshXPresetCombo();
        saveOpenRouterDefaults();
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(
                QString("<span style='color:#e67e22;'>[PRESET]</span> Deleted '%1' (current overrides kept as Custom).")
                    .arg(targetName.toHtmlEscaped()));
        }
    }
}

QString AiAssistWidget::startXPromptTimer(qint64 startMs) {
    if (mXActivePromptId != 0) {
        finishXPromptTimer(QStringLiteral("#95a5a6"));
    }
    mXActivePromptStartMs = (startMs > 0) ? startMs : QDateTime::currentMSecsSinceEpoch();
    mXActivePromptId = ++mXPromptTimerSeq;
    double initSec = qMax(0.0, (QDateTime::currentMSecsSinceEpoch() - mXActivePromptStartMs) / 1000.0);
    mXActivePromptToken = QString::fromUtf8("[\xE2\x8F\xB1 #%1: %2s]").arg(mXActivePromptId).arg(initSec, 0, 'f', 1);

    if (!mXPromptElapsedTimer) {
        mXPromptElapsedTimer = new QTimer(this);
        mXPromptElapsedTimer->setInterval(100);
        connect(mXPromptElapsedTimer, &QTimer::timeout, this, &AiAssistWidget::updateXPromptTimerDisplay);
    }
    mXPromptElapsedTimer->start(100);

    return QString("<span style='color:#f1c40f; font-weight:bold;'>%1</span>").arg(mXActivePromptToken.toHtmlEscaped());
}

void AiAssistWidget::updateXPromptTimerDisplay() {
    if (mXActivePromptId == 0 || mXActivePromptToken.isEmpty() || !mXAutoAppendLog)
        return;
    double elapsed = qMax(0.0, (QDateTime::currentMSecsSinceEpoch() - mXActivePromptStartMs) / 1000.0);
    QString nextToken = QString::fromUtf8("[\xE2\x8F\xB1 #%1: %2s]").arg(mXActivePromptId).arg(elapsed, 0, 'f', 1);
    if (nextToken == mXActivePromptToken)
        return;

    QTextCursor c = mXAutoAppendLog->document()->find(mXActivePromptToken);
    if (!c.isNull()) {
        c.insertHtml(QString("<span style='color:#f1c40f; font-weight:bold;'>%1</span>").arg(nextToken.toHtmlEscaped()));
        mXActivePromptToken = nextToken;
    }
}

double AiAssistWidget::finishXPromptTimer(const QString& colorHex) {
    if (mXPromptElapsedTimer) {
        mXPromptElapsedTimer->stop();
    }
    if (mXActivePromptId == 0)
        return 0.0;

    double totalSec = qMax(0.0, (QDateTime::currentMSecsSinceEpoch() - mXActivePromptStartMs) / 1000.0);
    QString finalBadge = QString::fromUtf8("[\xE2\x8F\xB1 %1s]").arg(totalSec, 0, 'f', 1);

    if (mXAutoAppendLog && !mXActivePromptToken.isEmpty()) {
        QTextCursor c = mXAutoAppendLog->document()->find(mXActivePromptToken);
        if (!c.isNull()) {
            c.insertHtml(QString("<span style='color:%1; font-weight:bold;'>%2</span>").arg(colorHex, finalBadge.toHtmlEscaped()));
        }
    }

    mXActivePromptId = 0;
    mXActivePromptStartMs = 0;
    mXActivePromptToken.clear();
    return totalSec;
}

QString AiAssistWidget::formatMmSs(int totalSeconds) {
    const int clamped = qMax(0, totalSeconds);
    const int mins = clamped / 60;
    const int secs = clamped % 60;
    return QString("%1:%2").arg(mins, 2, 10, QChar('0')).arg(secs, 2, 10, QChar('0'));
}

double AiAssistWidget::estimateComposeDurationSeconds(const QString& code) {
    if (code.trimmed().isEmpty())
        return 0.0;

    // Strip block comments and line comments before summing wait expressions
    QString stripped = code;
    stripped.remove(QRegularExpression(QStringLiteral("/\\*.*?\\*/"), QRegularExpression::DotMatchesEverythingOption));
    stripped.remove(QRegularExpression(QStringLiteral("//[^\\n]*")));

    // Sum all explicit `<num>.wait` and `wait(<num>)` occurrences
    static const QRegularExpression dotWaitRx(QStringLiteral("(?<![\\d\\.])(\\d+(?:\\.\\d+)?)\\s*\\.wait\\b"));
    static const QRegularExpression fnWaitRx(QStringLiteral("\\bwait\\s*\\(\\s*(\\d+(?:\\.\\d+)?)\\s*\\)"));

    auto sumWaits = [&](const QString& segment) -> double {
        double s = 0.0;
        auto it1 = dotWaitRx.globalMatch(segment);
        while (it1.hasNext()) {
            s += it1.next().captured(1).toDouble();
        }
        auto it2 = fnWaitRx.globalMatch(segment);
        while (it2.hasNext()) {
            s += it2.next().captured(1).toDouble();
        }
        return s;
    };

    double totalSec = sumWaits(stripped);

    // Account for `<N>.do { ... <num>.wait ... }` loops (adds (N - 1) * innerWaits)
    static const QRegularExpression doLoopRx(QStringLiteral("(?<![\\d\\.])(\\d+)\\s*\\.do\\s*\\{([^\\{\\}]*)\\}"));
    auto loopIt = doLoopRx.globalMatch(stripped);
    while (loopIt.hasNext()) {
        auto m = loopIt.next();
        const int count = m.captured(1).toInt();
        if (count > 1) {
            const double innerWait = sumWaits(m.captured(2));
            if (innerWait > 0.0) {
                totalSec += (count - 1) * innerWait;
            }
        }
    }

    // Fallback: scan timestamp markers like `"1:36 - END"` if no explicit waits were found
    if (totalSec <= 0.0) {
        static const QRegularExpression tsRx(QStringLiteral("\"(\\d{1,2}):(\\d{2})\\s*[-\\x{2013}]"));
        double maxTs = 0.0;
        auto tsIt = tsRx.globalMatch(code);
        while (tsIt.hasNext()) {
            auto m = tsIt.next();
            const double secs = m.captured(1).toInt() * 60.0 + m.captured(2).toInt();
            if (secs > maxTs)
                maxTs = secs;
        }
        totalSec = maxTs;
    }

    return totalSec;
}

void AiAssistWidget::startComposeFailsafeCountdown(const QString& code) {
    stopComposeFailsafeCountdown(false);

    const double estSec = estimateComposeDurationSeconds(code);
    if (estSec <= 0.0) {
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(
                QStringLiteral("<span style='color:#9b59b6;'>[COMPOSE FAILSAFE \xE2\x8F\xB3]</span> Fixed-length score running (duration not explicitly bounded in Tdef)."));
        }
        if (mXComposeFailsafeTimerLabel) {
            mXComposeFailsafeTimerLabel->setVisible(false);
        }
        return;
    }

    mXComposeFailsafeTotalSec = qMax(1, qRound(estSec));
    mXComposeFailsafeEndMs = QDateTime::currentMSecsSinceEpoch() + static_cast<qint64>(mXComposeFailsafeTotalSec) * 1000LL;
    const int seq = ++mXComposeFailsafeSeq;
    const QString totalStr = formatMmSs(mXComposeFailsafeTotalSec);
    mXComposeFailsafeToken = QString::fromUtf8("[\xE2\x8F\xB3 #%1: %2 / %3]").arg(seq).arg(totalStr, totalStr);

    if (mXAutoAppendLog) {
        mXAutoAppendLog->append(
            QString("<span style='color:#9b59b6;'>[COMPOSE FAILSAFE \xE2\x8F\xB3]</span> Fixed-length score running &mdash; "
                    "<span style='color:#f39c12; font-weight:bold;'>%1</span>")
                .arg(mXComposeFailsafeToken.toHtmlEscaped()));
    }

    if (mXComposeFailsafeTimerLabel) {
        mXComposeFailsafeTimerLabel->setText(
            QString::fromUtf8("\xE2\x8F\xB3 Compose Failsafe: %1 / %2").arg(totalStr, totalStr));
        mXComposeFailsafeTimerLabel->setStyleSheet(
            "QLabel { background-color: #4a235a; color: #f8c471; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        mXComposeFailsafeTimerLabel->setVisible(true);
    }

    if (!mXComposeFailsafeCountdownTimer) {
        mXComposeFailsafeCountdownTimer = new QTimer(this);
        mXComposeFailsafeCountdownTimer->setInterval(250);
        connect(mXComposeFailsafeCountdownTimer, &QTimer::timeout, this, &AiAssistWidget::updateComposeFailsafeCountdown);
    }
    mXComposeFailsafeCountdownTimer->start(250);
}

void AiAssistWidget::updateComposeFailsafeCountdown() {
    if (mXComposeFailsafeEndMs <= 0 || mXComposeFailsafeTotalSec <= 0) {
        if (mXComposeFailsafeCountdownTimer)
            mXComposeFailsafeCountdownTimer->stop();
        return;
    }

    const qint64 remMs = mXComposeFailsafeEndMs - QDateTime::currentMSecsSinceEpoch();
    if (remMs <= 0) {
        stopComposeFailsafeCountdown(true);
        return;
    }

    const int remSec = qMax(0, static_cast<int>((remMs + 999) / 1000));
    const QString remStr = formatMmSs(remSec);
    const QString totalStr = formatMmSs(mXComposeFailsafeTotalSec);
    const QString nextToken = QString::fromUtf8("[\xE2\x8F\xB3 #%1: %2 / %3]").arg(mXComposeFailsafeSeq).arg(remStr, totalStr);

    if (mXComposeFailsafeTimerLabel) {
        mXComposeFailsafeTimerLabel->setText(
            QString::fromUtf8("\xE2\x8F\xB3 Compose Failsafe: %1 / %2").arg(remStr, totalStr));
        if (remSec <= 10) {
            mXComposeFailsafeTimerLabel->setStyleSheet(
                "QLabel { background-color: #7e5109; color: #f9e79f; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        }
    }

    if (nextToken != mXComposeFailsafeToken && mXAutoAppendLog && !mXComposeFailsafeToken.isEmpty()) {
        QTextCursor c = mXAutoAppendLog->document()->find(mXComposeFailsafeToken);
        if (!c.isNull()) {
            const QString colorHex = (remSec <= 10) ? QStringLiteral("#f1c40f") : QStringLiteral("#f39c12");
            c.insertHtml(QString("<span style='color:%1; font-weight:bold;'>%2</span>").arg(colorHex, nextToken.toHtmlEscaped()));
            mXComposeFailsafeToken = nextToken;
        }
    }
}

void AiAssistWidget::stopComposeFailsafeCountdown(bool finished) {
    if (mXComposeFailsafeCountdownTimer) {
        mXComposeFailsafeCountdownTimer->stop();
    }
    const QString totalStr = formatMmSs(mXComposeFailsafeTotalSec);
    if (mXAutoAppendLog && !mXComposeFailsafeToken.isEmpty()) {
        QTextCursor c = mXAutoAppendLog->document()->find(mXComposeFailsafeToken);
        if (!c.isNull()) {
            const QString badge = finished
                ? QString::fromUtf8("[\xE2\x8F\xB3 DONE (%1)]").arg(totalStr)
                : QString::fromUtf8("[\xE2\x8F\xB3 STOPPED (%1)]").arg(totalStr);
            const QString colorHex = finished ? QStringLiteral("#2ecc71") : QStringLiteral("#95a5a6");
            c.insertHtml(QString("<span style='color:%1; font-weight:bold;'>%2</span>").arg(colorHex, badge.toHtmlEscaped()));
        }
    }
    if (mXComposeFailsafeTimerLabel) {
        if (finished && mXComposeFailsafeTotalSec > 0) {
            mXComposeFailsafeTimerLabel->setText(
                QString::fromUtf8("\xE2\x9C\x94 Compose Failsafe Done (%1)").arg(totalStr));
            mXComposeFailsafeTimerLabel->setStyleSheet(
                "QLabel { background-color: #145a32; color: #82e0aa; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
            mXComposeFailsafeTimerLabel->setVisible(true);
        } else {
            mXComposeFailsafeTimerLabel->setVisible(false);
        }
    }
    mXComposeFailsafeEndMs = 0;
    mXComposeFailsafeTotalSec = 0;
    mXComposeFailsafeToken.clear();
}

void AiAssistWidget::onXAppendClicked() {
    if (mLiveDictationActive && mLiveDictationEditor == mXPrompt) {
        clearLiveDictationPreview();
    }
    QString prompt = mXPrompt->toPlainText().trimmed();
    if (prompt.isEmpty()) return;

    const bool autoSwitch = (mXAutoSwitchCheck && mXAutoSwitchCheck->isChecked());
    const QString mode = currentXAppendMode();
    if (autoSwitch) {
        if (!hasApiKeyForModel(QStringLiteral("openrouter:~typesafe/jev-latest"))) {
            QMessageBox::warning(this, tr("Missing API Key"),
                                 tr("No OpenRouter API key found for Jev (Auto Switch Case). Please configure OPENROUTER_API_KEY in the API settings."));
            return;
        }
    } else {
        const QString targetModel = effectiveXAppendModelKey(mode);
        if (!hasApiKeyForModel(targetModel)) {
            QMessageBox::warning(this, tr("Missing API Key"),
                                 tr("No API key found for %1. Please configure it in the API settings.").arg(targetModel));
            return;
        }
    }

    if (!prompt.trimmed().isEmpty()) {
        mXLastSentPrompt = prompt.trimmed();
    }
    qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    const bool canDispatchNow = !autoSwitch && mDaemonReady && isXAppendLaneFree(mode);
    if (!canDispatchNow) {
        if (autoSwitch && !mDaemonBusy && mCurrentProcess == nullptr && !mValidationBusy && !mXFallbackInFlight && !mXErrorCheckInFlight && !mWaitingForErrorCheck) {
            classifyAndSubmitCrossAppend(prompt, mode, false, nowMs);
            return;
        }
        mXAppendQueue.enqueue({ prompt, mode, XJobKind::Dictation, nowMs, autoSwitch });
        mXAutoAppendLog->append(QString("<span style='color:#888;'>[WAIT]</span> %1 lane busy, %2 block(s) queued")
            .arg(isHeavyXAppendMode(mode) ? QStringLiteral("Heavy") : QStringLiteral("Fast"))
            .arg(mXAppendQueue.size()));
        updateCancelButtonState();
        processXAppendQueue(false);
        return;
    }

    submitCrossAppendForBlock(prompt, mode, false, nowMs);
}

void AiAssistWidget::classifyAndSubmitCrossAppend(const QString& prompt, const QString& fallbackMode,
                                                  bool isValidation, qint64 enqueuedAtMs) {
    if (prompt.isEmpty()) return;

    if (!hasApiKeyForModel(QStringLiteral("openrouter:~typesafe/jev-latest"))) {
        QMessageBox::warning(this, tr("Missing API Key"),
                             tr("No OpenRouter API key found for Jev (Auto Switch Case). Please configure OPENROUTER_API_KEY in the API settings."));
        processXAppendQueue();
        return;
    }

    if (mDaemonBusy || mCurrentProcess != nullptr) {
        mXAppendQueue.prepend({ prompt, fallbackMode, isValidation ? XJobKind::ValidationSend : XJobKind::Dictation, enqueuedAtMs, true });
        mXAutoAppendLog->append(QString("<span style='color:#888;'>[WAIT]</span> Daemon busy, %1 block(s) queued")
            .arg(mXAppendQueue.size()));
        return;
    }

    mFullStatusText = tr("Classifying X-Append case with Jev...");
    mStatusBtn->setText(mFullStatusText);

    const QString timerBadgeHtml = startXPromptTimer(enqueuedAtMs);
    mXAutoAppendLog->append(QString("<span style='color:#1abc9c;'>[AUTO-SWITCH]</span> %1 Classifying prompt with Jev: <span style='color:#ddd;'>%2</span>")
        .arg(timerBadgeHtml, prompt.left(100).toHtmlEscaped()));

    QJsonObject clsData = basePayload();
    clsData["prompt"] = prompt;
    clsData["composition_state"] = mCompositionState;
    clsData["fallback_mode"] = fallbackMode;

    runBackendCommand("classify_xappend_mode", clsData, [this, prompt, fallbackMode, isValidation, enqueuedAtMs](const QJsonObject& clsRes) {
        QString chosenMode = clsRes["mode"].toString().trimmed().toLower();
        if (chosenMode != QLatin1String("append")
            && chosenMode != QLatin1String("compose")
            && chosenMode != QLatin1String("design")
            && chosenMode != QLatin1String("generate")) {
            chosenMode = fallbackMode;
        }

        const bool usedFallback = clsRes["fallback"].toBool(false);
        const double confPct = clsRes["confidence"].toDouble(0.0) * 100.0;
        const double timeS = clsRes["time_s"].toDouble(0.0);
        const double costUsd = clsRes["cost"].toDouble(0.0);
        const double energyKwh = clsRes["energy_kwh"].toDouble(0.0);
        const double gwpKg = clsRes["gwp_kg"].toDouble(0.0);
        const QJsonObject probs = clsRes["probabilities"].toObject();
        const QString jevModel = clsRes["model"].toString(QStringLiteral("~typesafe/jev-latest"));

        // Update the X-Append radio button to reflect Jev's decision for the active prompt
        selectXAppendModeRadio(chosenMode);

        qDebug() << "[CrossAppend][Jev]"
                 << "| chosen:" << chosenMode
                 << "| conf:" << confPct
                 << "| time_s:" << timeS
                 << "| cost_usd:" << costUsd
                 << "| energy_kwh:" << energyKwh
                 << "| gwp_kg:" << gwpKg
                 << "| fallback:" << usedFallback
                 << "| model:" << jevModel
                 << "| probs:" << probs;

        if (usedFallback) {
            const QString jevErr = clsRes["jev_error"].toString(tr("Unknown error"));
            mXAutoAppendLog->append(
                QString("<span style='color:#e67e22;'>[JEV FALLBACK &rarr; %1]</span> %2")
                    .arg(chosenMode.toUpper(), jevErr.left(180).toHtmlEscaped()));
        } else {
            mXAutoAppendLog->append(
                QString("<span style='color:#1abc9c;'>[JEV &rarr; %1]</span> conf=%2% (gen:%3 des:%4 cmp:%5 app:%6 | %7s | $%8 | %9 kWh / %10g CO2)")
                    .arg(chosenMode.toUpper())
                    .arg(qRound(confPct))
                    .arg(probs["generate"].toDouble(0.0), 0, 'f', 2)
                    .arg(probs["design"].toDouble(0.0), 0, 'f', 2)
                    .arg(probs["compose"].toDouble(0.0), 0, 'f', 2)
                    .arg(probs["append"].toDouble(0.0), 0, 'f', 2)
                    .arg(timeS, 0, 'f', 2)
                    .arg(costUsd, 0, 'f', 6)
                    .arg(energyKwh, 0, 'f', 5)
                    .arg(gwpKg * 1000.0, 0, 'f', 3));
        }

        // Freeze the [AUTO-SWITCH] timer at Jev's actual classification latency so
        // the subsequent LLM generation gets its own live timer on [SENDING - <MODE>]
        // and slow generation never looks like a slow Jev classification.
        finishXPromptTimer(usedFallback ? QStringLiteral("#e67e22") : QStringLiteral("#1abc9c"));
        submitCrossAppendForBlock(prompt, chosenMode, isValidation, QDateTime::currentMSecsSinceEpoch(), false);
    });
}

void AiAssistWidget::submitCrossAppendForBlock(const QString& prompt, const QString& mode, bool isValidation, qint64 enqueuedAtMs, bool reuseActiveTimer) {
    if (prompt.isEmpty()) return;

    const QString usedModel = effectiveXAppendModelKey(mode);
    if (!hasApiKeyForModel(usedModel)) {
        if (reuseActiveTimer && mXActivePromptId != 0) {
            finishXPromptTimer(QStringLiteral("#e74c3c"));
        }
        QMessageBox::warning(this, tr("Missing API Key"),
                             tr("No API key found for %1. Please configure it in the API settings.").arg(usedModel));
        processXAppendQueue();
        return;
    }

    if (!isXAppendLaneFree(mode)) {
        mXAppendQueue.prepend({ prompt, mode, isValidation ? XJobKind::ValidationSend : XJobKind::Dictation, enqueuedAtMs, false });
        mXAutoAppendLog->append(QString("<span style='color:#888;'>[WAIT]</span> %1 lane busy, %2 block(s) queued")
            .arg(isHeavyXAppendMode(mode) ? QStringLiteral("Heavy") : QStringLiteral("Fast"))
            .arg(mXAppendQueue.size()));
        updateCancelButtonState();
        return;
    }

    const bool useLeanPrompt = (mode != "append") && mXLeanPromptCheck && mXLeanPromptCheck->isChecked();
    const QString modeBadge = useLeanPrompt
        ? (mode.toUpper() + QString::fromUtf8(" \xC2\xB7 LEAN"))
        : mode.toUpper();

    qDebug() << "[CrossAppend] submitCrossAppendForBlock called"
             << "| mode:" << mode
             << "| model:" << usedModel
             << "| lean:" << useLeanPrompt
             << "| validation:" << isValidation
             << "| prompt:" << prompt.left(80)
             << "| mDaemonBusy:" << mDaemonBusy;

    mFullStatusText = isValidation ? tr("Processing Cross-Append (validation)...") : tr("Processing Cross-Append...");
    mStatusBtn->setText(mFullStatusText);

    const bool hasLiveTimer = reuseActiveTimer && (mXActivePromptId != 0);
    const QString timerBadgeHtml = hasLiveTimer ? QString() : startXPromptTimer(enqueuedAtMs);
    const QString timerSeg = timerBadgeHtml.isEmpty() ? QString() : (timerBadgeHtml + QStringLiteral(" "));
    if (isValidation) {
        mXAutoAppendLog->append(QString("<span style='color:#9b59b6;'>[VALIDATION - SENDING - %1]</span> <span style='color:#7fb3d5;'>[%2]</span> %3<span style='color:#ddd;'>%4</span>")
            .arg(modeBadge, usedModel.toHtmlEscaped(), timerSeg, prompt.left(100).toHtmlEscaped()));
    } else {
        mXAutoAppendLog->append(QString("<span style='color:#f39c12;'>[SENDING - %1]</span> <span style='color:#7fb3d5;'>[%2]</span> %3<span style='color:#ddd;'>%4</span>")
            .arg(modeBadge, usedModel.toHtmlEscaped(), timerSeg, prompt.left(100).toHtmlEscaped()));
    }
        
    Document* doc = Main::instance()->documentManager()->activeDocument();
    if (doc) {
        QString docText = doc->textDocument()->toPlainText();
        if (!docText.contains("History.clear.start;")) {
            QTextCursor cursor(doc->textDocument());
            cursor.movePosition(QTextCursor::Start);
            QString startCode = "History.clear.start;";
            cursor.insertText(startCode + "\n\n");
            Main::evaluateCode(startCode);

            cursor.movePosition(QTextCursor::End);
            QString timestamp = QDateTime::currentDateTime().toString("yyyy-MM-dd_HH-mm-ss");
            QString endCode = QString("\n\n//History.end;\n//History.saveStory(\"C:/Users/Bruno Gazoni/Desktop/supercollider-project/supercollider-AI-assist/sc-gen-rag/sc-files/session-recordings/%1.scd\");\n").arg(timestamp);
            cursor.insertText(endCode);
        }
    }

    if (mXMultitrackRecCheck && mXMultitrackRecCheck->isChecked()) {
        emit xAppendMultitrackRecRequested();
    }

    QJsonObject data = basePayload();
    data["prompt"] = prompt;
    data["mode"] = mode;
    data["lean_prompt"] = useLeanPrompt;
    data["composition_state"] = mCompositionState;
    data["use_kb"] = mXUseKbCheck->isChecked();
    data["model"] = usedModel;
    
    // Pass appropriate sys_msgs depending on the mode (used when lean_prompt is false, or for append)
    if (mode == "append") {
        data["sys_msgs"] = QJsonArray::fromStringList(mAppendSysMsgs);
    } else if (mode == "compose") {
        data["plan_sys_msgs"] = QJsonArray::fromStringList(mComposePlanSysMsgs);
        data["code_sys_msgs"] = QJsonArray::fromStringList(mComposeCodeSysMsgs);
        data["include_ending"] = true; // explicitly asked by user
    } else if (mode == "design") {
        data["plan_sys_msgs"] = QJsonArray::fromStringList(mDesignPlanSysMsgs);
        data["code_sys_msgs"] = QJsonArray::fromStringList(mDesignCodeSysMsgs);
    } else if (mode == "generate") {
        data["plan_sys_msgs"] = QJsonArray::fromStringList(mGenPlanSysMsgs);
        data["code_sys_msgs"] = QJsonArray::fromStringList(mGenCodeSysMsgs);
    }

    const QString okTag = isValidation ? QStringLiteral("[VALIDATION OK]") : QStringLiteral("[OK]");
    const QString lane = isHeavyXAppendMode(mode) ? QStringLiteral("heavy") : QStringLiteral("fast");
    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
    const QString previewHeader = PromptNavBar::formatHeaderComment(mode, previewIdx, prompt, usedModel);

    // Strategy B: Dispatch concurrently on the appropriate lane (Heavy vs Fast).
    // Do NOT eagerly claim the editor stream here — whichever lane emits its first token
    // while the editor stream lock is free claims it (TTFT-first).
    runParallelBackendCommand(
        QStringLiteral("cross_append"),
        data,
        lane,
        mode,
        prompt,
        usedModel,
        previewHeader,
        [this, mode, prompt, usedModel, okTag, useLeanPrompt](
            const QJsonObject& result, bool ownedStream, int ttftMs, qint64 startedAtMs) {
            PendingXCommit commit;
            commit.result = result;
            commit.mode = mode;
            commit.prompt = prompt;
            commit.model = usedModel;
            commit.okTag = okTag;
            commit.useLeanPrompt = useLeanPrompt;
            commit.ownedStream = ownedStream;
            commit.ttftMs = ttftMs;
            commit.startedAtMs = startedAtMs;

            const bool commitPipelineBusy = mValidationBusy || mXFallbackInFlight || mXErrorCheckInFlight || mWaitingForErrorCheck;
            if (commitPipelineBusy) {
                if (commit.ownedStream) {
                    // Release live stream preview cleanly so the other lane can stream immediately;
                    // the final code is preserved in `commit.result` and will insert atomically when drained.
                    clearActiveStreamPreview();
                    commit.ownedStream = false;
                }
                mPendingXCommitQueue.enqueue(std::move(commit));
                if (mXAutoAppendLog) {
                    mXAutoAppendLog->append(
                        QString("<span style='color:#5dade2;'>[PARALLEL · %1]</span> API finished (TTFT %2s) — queued for validation (%3 pending)")
                            .arg(mode.toUpper())
                            .arg(ttftMs >= 0 ? (ttftMs / 1000.0) : 0.0, 0, 'f', 1)
                            .arg(mPendingXCommitQueue.size()));
                }
                return;
            }

            finalizeParallelCrossAppendResult(commit);
        });
}

void AiAssistWidget::drainPendingXCommits() {
    if (mPendingXCommitQueue.isEmpty())
        return;
    if (mValidationBusy || mXFallbackInFlight || mXErrorCheckInFlight || mWaitingForErrorCheck)
        return;
    PendingXCommit next = mPendingXCommitQueue.dequeue();
    finalizeParallelCrossAppendResult(next);
}

void AiAssistWidget::finalizeParallelCrossAppendResult(const PendingXCommit& commit) {
    const QJsonObject& result = commit.result;
    const QString& mode = commit.mode;
    const QString& prompt = commit.prompt;
    const QString& usedModel = commit.model;
    const QString& okTag = commit.okTag;
    const bool useLeanPrompt = commit.useLeanPrompt;

    mXCurrentPrompt = prompt;
    mXCurrentModel = usedModel;

    QString code = result["code"].toString();
    QString plan = result["plan"].toString(); // empty for append and lean_prompt
    QString fallbackCode = result["rag_fallback"].toString();
    mRagFallbackCode = fallbackCode;
    mPendingFallbackMode = mode;

    qDebug() << "[CrossAppend] cross_append callback received"
             << "| hasCode:" << !code.isEmpty()
             << "| hasFallback:" << !fallbackCode.isEmpty()
             << "| mode:" << mode
             << "| lean:" << useLeanPrompt
             << "| ownedStream:" << commit.ownedStream
             << "| ttftMs:" << commit.ttftMs;

    if (!plan.isEmpty()) {
        mXAutoAppendLog->append(QString("<span style='color:#3498db;'>[PLAN]</span> Generated %1 chars").arg(plan.length()));
        if (mode == "compose") {
            mComposePrompt->setPlainText(prompt);
            mComposePlanOutput->setPlainText(plan);
        } else if (mode == "design") {
            mDesignPrompt->setPlainText(prompt);
            mDesignPlanOutput->setPlainText(plan);
        } else if (mode == "generate") {
            mGenPrompt->setPlainText(prompt);
            mGenPlanOutput->setPlainText(plan);
        }
    } else if (mode == "append") {
        if (mAppendPrompt && !(mLiveDictationActive && mLiveDictationEditor == mAppendPrompt)) {
            QString existing = mAppendPrompt->toPlainText();
            if (!existing.endsWith(prompt)) {
                if (!existing.isEmpty()) {
                    ++mDictationBlockIndex;
                    existing += QString("\n%1) \u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\n").arg(mDictationBlockIndex);
                } else if (mDictationBlockIndex == 0) {
                    mDictationBlockIndex = 1;
                }
                existing += prompt;
                mAppendPrompt->setPlainText(existing);
                QTextCursor cur = mAppendPrompt->textCursor();
                cur.movePosition(QTextCursor::End);
                mAppendPrompt->setTextCursor(cur);
            }
        }
    }

    const QString trimmedCode = code.trimmed();
    const bool isApiErrorCode = trimmedCode.startsWith(QStringLiteral("// API error:"))
        || trimmedCode.startsWith(QStringLiteral("// Error in lean"));
    if (trimmedCode.isEmpty() || isApiErrorCode) {
        if (commit.ownedStream) {
            clearActiveStreamPreview();
        }
        const QString warnMsg = isApiErrorCode
            ? trimmedCode.section(QLatin1Char('\n'), 0, 0).left(180)
            : tr("LLM returned empty code");
        mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[WARN]</span> %1").arg(warnMsg.toHtmlEscaped()));
        if (!fallbackCode.isEmpty()) {
            QString fbKind = (mode == "design") ? tr("Randomized Subtractive Synth") : tr("RAG Block");
            mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[FALLBACK - %1]</span> Applying %2 fallback due to %3...")
                .arg(mode.toUpper(), fbKind, isApiErrorCode ? tr("API error/timeout") : tr("empty LLM code")));
            runRagFailsafeCode(fallbackCode, mode, [this, mode]() {
                double totalSec = finishXPromptTimer(QStringLiteral("#e67e22"));
                mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[FALLBACK OK - %1]</span> Fallback block inserted + evaluated (%2s)")
                    .arg(mode.toUpper()).arg(totalSec, 0, 'f', 1));
                mRagFallbackCode.clear();
                processXAppendQueue();
            });
        } else {
            finishXPromptTimer(QStringLiteral("#e74c3c"));
            processXAppendQueue();
        }
        return;
    }

    const int maxFixAttempts = (mXAutoFixCheck && mXAutoFixCheck->isChecked() && mXAutoFixAttemptsCombo)
        ? qBound(1, mXAutoFixAttemptsCombo->currentData().toInt(), 5)
        : 0;
    mXErrorCheckInFlight = false;
    mXLastInsertedChunk.clear();
    mXLastNavEntryId = 0;
    mXLastNavDoc = nullptr;

    mXStreamDoc = nullptr;
    mXStreamOuterStart = -1;
    mXStreamBlockStart = -1;
    mXStreamBlockLen = 0;
    mXStreamOuterLen = 0;
    if (Document* doc = Main::instance()->documentManager()->activeDocument()) {
        const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
        const QString headerLine = PromptNavBar::formatHeaderComment(mode, navIdx, prompt, usedModel);
        const QString trimmedCandidate = code.trimmed();
        const QString blockWithHeader = trimmedCandidate.startsWith(QStringLiteral("/// "))
            ? trimmedCandidate
            : (headerLine + QStringLiteral("\n") + trimmedCandidate);
        int blockLen = 0;
        int outerStart = -1;
        int outerLen = 0;
        int blockStart = 0;

        if (commit.ownedStream) {
            blockStart = commitStreamedCodeBlock(doc, blockWithHeader, true, blockLen, &outerStart, &outerLen);
        } else {
            // Strategy B atomic commit for a buffered parallel job:
            // If the OTHER lane is currently streaming live into `doc`, insert cleanly strictly BEFORE
            // its live stream region and shift its offsets so blocks NEVER overwrite or intersect!
            QTextDocument* textDoc = doc->textDocument();
            QTextCursor cursor(textDoc);
            const QString docText = textDoc->toPlainText();
            blockLen = blockWithHeader.length();

            if (mStreamTarget == StreamTarget::Code && mStreamHasInserted && mStreamDoc == doc
                && mStreamOuterStartPos >= 0 && mStreamOuterStartPos <= docText.length()) {
                const int activeBlockStart = mStreamOuterStartPos;
                QString prefix;
                if (activeBlockStart > 0 && !docText.left(activeBlockStart).endsWith(QStringLiteral("\n\n"))) {
                    prefix = docText.left(activeBlockStart).endsWith(QLatin1Char('\n'))
                        ? QStringLiteral("\n")
                        : QStringLiteral("\n\n");
                }
                const QString chunk = prefix + blockWithHeader + QStringLiteral("\n\n");
                cursor.setPosition(activeBlockStart);
                outerStart = activeBlockStart;
                blockStart = activeBlockStart + prefix.length();
                outerLen = chunk.length();
                cursor.insertText(chunk);
                shiftActiveStreamOffsets(doc, activeBlockStart, chunk.length());
            } else {
                const int historyIdx = docText.lastIndexOf(QStringLiteral("//History.end;"));
                if (historyIdx != -1) {
                    cursor.setPosition(historyIdx);
                    outerStart = historyIdx;
                    blockStart = historyIdx;
                    const QString chunk = blockWithHeader + QLatin1String("\n\n");
                    cursor.insertText(chunk);
                    outerLen = chunk.length();
                } else {
                    cursor.movePosition(QTextCursor::End);
                    outerStart = cursor.position();
                    blockStart = outerStart + 2;
                    const QString chunk = QLatin1String("\n\n") + blockWithHeader;
                    cursor.insertText(chunk);
                    outerLen = chunk.length();
                }
            }
        }
        mXStreamDoc = doc;
        mXStreamOuterStart = outerStart;
        mXStreamBlockStart = blockStart;
        mXStreamBlockLen = blockLen;
        mXStreamOuterLen = outerLen;
    } else if (commit.ownedStream) {
        clearActiveStreamPreview();
    }

    validateAndCommitOrFixXAppend(code, mode, okTag, fallbackCode, 0, maxFixAttempts);
}

void AiAssistWidget::onMainServerErrorAutoFix() {
    if (!mXErrorCheckInFlight) return;
    mXErrorCheckInFlight = false;

    const QString candidateCode = mXCurrentCandidateCode;
    const QString mode = mXCurrentMode;
    const QString okTag = mXCurrentOkTag;
    const QString fallbackCode = mRagFallbackCode;
    const int fixAttempt = mXCurrentFixAttempt;
    const int maxFixAttempts = mXCurrentMaxFixAttempts;
    const QString errTrace = mLastStackTrace.trimmed().isEmpty()
        ? tr("Runtime error detected on main server")
        : mLastStackTrace;

    // Remove the broken block (and its quiet lines) that was just inserted into the document
    if (!mXLastInsertedChunk.isEmpty()) {
        Document* doc = Main::instance()->documentManager()->activeDocument();
        if (doc) {
            QString docText = doc->textDocument()->toPlainText();
            int idx = docText.lastIndexOf(mXLastInsertedChunk);
            if (idx != -1) {
                QTextCursor cursor(doc->textDocument());
                cursor.setPosition(idx);
                cursor.setPosition(idx + mXLastInsertedChunk.length(), QTextCursor::KeepAnchor);
                cursor.removeSelectedText();
            }
        }
        mXLastInsertedChunk.clear();
    }
    if (mXLastNavDoc && mXLastNavEntryId > 0) {
        removePromptNavEntry(mXLastNavDoc, mXLastNavEntryId);
        mXLastNavEntryId = 0;
        mXLastNavDoc = nullptr;
    }

    QString firstErrLine = errTrace.trimmed().section('\n', 0, 0).trimmed();
    QString errSummary = firstErrLine.isEmpty() ? tr("Main server runtime error") : firstErrLine.left(220);
    if (fixAttempt == 0) {
        mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[MAIN-SERVER \xE2\x9C\x96]</span> Main server runtime error (%1): <span style='color:#f1948a;'>%2</span>")
            .arg(mode.toUpper()).arg(errSummary.toHtmlEscaped()));
    } else {
        mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[MAIN-SERVER \xE2\x9C\x96]</span> Auto-Fix #%1/%2 main server error (%3): <span style='color:#f1948a;'>%4</span>")
            .arg(fixAttempt).arg(maxFixAttempts).arg(mode.toUpper()).arg(errSummary.toHtmlEscaped()));
    }

    if (fixAttempt >= maxFixAttempts) {
        applyRagFallback();
        return;
    }

    const QString fixModel = effectiveXAppendModelKey(mode);
    mXCurrentModel = fixModel;
    const int nextAttempt = fixAttempt + 1;
    mXAutoAppendLog->append(QString("<span style='color:#f39c12;'>[AUTO-FIX \xF0\x9F\x94\xA7 #%1/%2 - %3]</span> <span style='color:#7fb3d5;'>[%4]</span> Sending failed block + main-server stack trace through Fix pipeline...")
        .arg(nextAttempt).arg(maxFixAttempts).arg(mode.toUpper(), fixModel.toHtmlEscaped()));
    mFullStatusText = tr("Auto-Fix (%1/%2) for %3...").arg(nextAttempt).arg(maxFixAttempts).arg(mode);
    mStatusBtn->setText(mFullStatusText);
    if (mValServerStatusLabel) {
        mValServerStatusLabel->setText(tr("\xF0\x9F\x94\xA7 Auto-Fix #%1/%2").arg(nextAttempt).arg(maxFixAttempts));
        mValServerStatusLabel->setStyleSheet(
            "QLabel { background-color: #7e5109; color: #f8c471; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    }

    QJsonObject fixData = basePayload();
    fixData["block"] = candidateCode;
    fixData["error"] = errTrace;
    fixData["mode"] = mode;
    fixData["is_cross_append"] = true;
    fixData["model"] = fixModel;
    fixData["sys_msgs"] = QJsonArray::fromStringList(mFixSysMsgs);

    runBackendCommand("fix", fixData, [this, candidateCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts](const QJsonObject& fixResult) {
        QString fixedCode = fixResult["code"].toString();
        if (fixedCode.trimmed().isEmpty()) {
            mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[AUTO-FIX \xE2\x9C\x96 #%1/%2]</span> Fix pipeline returned empty code.")
                .arg(nextAttempt).arg(maxFixAttempts));
            // Continue with candidateCode so if nextAttempt < maxFixAttempts we still try remaining attempts,
            // and only trigger failsafe when nextAttempt == maxFixAttempts.
            validateAndCommitOrFixXAppend(candidateCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts);
            return;
        }
        validateAndCommitOrFixXAppend(fixedCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts);
    });
}

void AiAssistWidget::validateAndCommitOrFixXAppend(const QString& candidateCode, const QString& mode,
                                                   const QString& okTag, const QString& fallbackCode,
                                                   int fixAttempt, int maxFixAttempts) {
    if (fixAttempt == 0) {
        mXAutoAppendLog->append(QString("<span style='color:#5dade2;'>[VAL-SERVER \xE2\x96\xB6]</span> Dry-running %1 block (%2 chars) on parallel validation server...")
            .arg(mode.toUpper()).arg(candidateCode.length()));
    } else {
        mXAutoAppendLog->append(QString("<span style='color:#5dade2;'>[VAL-SERVER \xE2\x96\xB6]</span> Re-validating Auto-Fix #%1/%2 (%3, %4 chars) on parallel validation server...")
            .arg(fixAttempt).arg(maxFixAttempts).arg(mode.toUpper()).arg(candidateCode.length()));
    }

    validateCodeOnParallelServer(candidateCode, mode, [this, candidateCode, mode, okTag, fallbackCode, fixAttempt, maxFixAttempts](bool valid, const QString& valError) {
        auto applyFallbackNow = [this, mode, fallbackCode, fixAttempt, maxFixAttempts]() {
            mXErrorCheckInFlight = false;
            mXFallbackInFlight = true;
            updateCancelButtonState();
            QPointer<Document> failedDoc = mXStreamDoc;
            const int failedStart = mXStreamOuterStart;
            const int failedLen = mXStreamOuterLen;
            mXStreamDoc = nullptr;
            mXStreamOuterStart = -1;
            mXStreamBlockStart = -1;
            mXStreamBlockLen = 0;
            mXStreamOuterLen = 0;

            if (mValServerStatusLabel) {
                mValServerStatusLabel->setText(tr("\xE2\x9C\x96 Failed (Fallback)"));
                mValServerStatusLabel->setStyleSheet(
                    "QLabel { background-color: #641e16; color: #f1948a; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
            }
            if (fixAttempt > 0 && maxFixAttempts > 0) {
                mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[AUTO-FIX \xE2\x9C\x96]</span> Exhausted %1/%2 Auto-Fix attempt(s) without valid code \xE2\x86\x92 triggering failsafe...")
                    .arg(fixAttempt).arg(maxFixAttempts));
                // Mark the last unverified xappend_auto_fix entry in .pending_fixes.json so broken/misdiagnosed
                // fixes are skipped during shutdown self-improvement.
                const QString pendingPath = QFileInfo(backendScriptPath()).absolutePath()
                    + QStringLiteral("/use-logs/.pending_fixes.json");
                QFile pf(pendingPath);
                if (pf.open(QIODevice::ReadOnly)) {
                    QJsonDocument pdoc = QJsonDocument::fromJson(pf.readAll());
                    pf.close();
                    if (pdoc.isArray()) {
                        QJsonArray parr = pdoc.array();
                        bool modified = false;
                        for (int i = parr.size() - 1; i >= 0; --i) {
                            QJsonObject obj = parr[i].toObject();
                            if (obj.value(QStringLiteral("source")).toString() == QStringLiteral("xappend_auto_fix")
                                && obj.value(QStringLiteral("mode")).toString() == mode) {
                                obj[QStringLiteral("verified")] = false;
                                parr[i] = obj;
                                modified = true;
                                break;
                            }
                        }
                        if (modified && pf.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
                            pf.write(QJsonDocument(parr).toJson(QJsonDocument::Indented));
                            pf.close();
                        }
                    }
                }
            }
            flashFailedBlockRedAndRemove(failedDoc, failedStart, failedLen, [this, mode, fallbackCode]() {
                if (!fallbackCode.isEmpty()) {
                    QString fbKind = (mode == "design") ? tr("Randomized Subtractive Synth") : tr("RAG Block");
                    mXAutoAppendLog->append(QString("<span style='color:#e67e22;'>[FALLBACK \xE2\x9A\xA1 %1]</span> Skipping broken LLM block and applying %2 (%3 chars)...")
                        .arg(mode.toUpper()).arg(fbKind).arg(fallbackCode.length()));
                    mFullStatusText = tr("Validation failed \xE2\x86\x92 applying %1 fallback").arg(mode);
                    mStatusBtn->setText(mFullStatusText);
                    runRagFailsafeCode(fallbackCode, mode, [this, mode]() {
                        double totalSec = finishXPromptTimer(QStringLiteral("#e67e22"));
                        mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[FALLBACK OK - %1]</span> Fallback block inserted + evaluated (%2s)")
                            .arg(mode.toUpper()).arg(totalSec, 0, 'f', 1));
                        mRagFallbackCode.clear();
                        processXAppendQueue();
                    });
                } else {
                    mXFallbackInFlight = false;
                    finishXPromptTimer(QStringLiteral("#e74c3c"));
                    mFullStatusText = tr("Validation failed (no fallback available)");
                    mStatusBtn->setText(mFullStatusText);
                    updateCancelButtonState();
                    processXAppendQueue();
                }
            });
        };

        if (!valid) {
            // Mirror failed block + stack trace into the Fix tab fields
            mLastEvaluatedCode = candidateCode;
            mLastStackTrace = valError;
            if (mFixBlock) mFixBlock->setPlainText(candidateCode);
            if (mFixStackTrace) mFixStackTrace->setPlainText(valError);

            QString firstErrLine = valError.trimmed().section('\n', 0, 0).trimmed();
            QString errSummary = firstErrLine.isEmpty() ? tr("Unknown validation error") : firstErrLine.left(220);
            if (fixAttempt == 0) {
                mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[VAL-SERVER \xE2\x9C\x96]</span> Parallel validation failed (%1): <span style='color:#f1948a;'>%2</span>")
                    .arg(mode.toUpper()).arg(errSummary.toHtmlEscaped()));
            } else {
                mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[VAL-SERVER \xE2\x9C\x96]</span> Auto-Fix #%1/%2 validation failed (%3): <span style='color:#f1948a;'>%4</span>")
                    .arg(fixAttempt).arg(maxFixAttempts).arg(mode.toUpper()).arg(errSummary.toHtmlEscaped()));
            }

            // If Auto Fix is enabled and we still have attempts remaining, route through the Fix pipeline
            if (mXAutoFixCheck && mXAutoFixCheck->isChecked() && fixAttempt < maxFixAttempts) {
                const QString fixModel = effectiveXAppendModelKey(mode);
                mXCurrentModel = fixModel;
                const int nextAttempt = fixAttempt + 1;
                mXAutoAppendLog->append(QString("<span style='color:#f39c12;'>[AUTO-FIX \xF0\x9F\x94\xA7 #%1/%2 - %3]</span> <span style='color:#7fb3d5;'>[%4]</span> Sending failed block + stack trace through Fix pipeline...")
                    .arg(nextAttempt).arg(maxFixAttempts).arg(mode.toUpper(), fixModel.toHtmlEscaped()));
                mFullStatusText = tr("Auto-Fix (%1/%2) for %3...").arg(nextAttempt).arg(maxFixAttempts).arg(mode);
                mStatusBtn->setText(mFullStatusText);
                if (mValServerStatusLabel) {
                    mValServerStatusLabel->setText(tr("\xF0\x9F\x94\xA7 Auto-Fix #%1/%2").arg(nextAttempt).arg(maxFixAttempts));
                    mValServerStatusLabel->setStyleSheet(
                        "QLabel { background-color: #7e5109; color: #f8c471; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
                }

                QJsonObject fixData = basePayload();
                fixData["block"] = candidateCode;
                fixData["error"] = valError;
                fixData["mode"] = mode;
                fixData["is_cross_append"] = true;
                fixData["lean_prompt"] = (mXLeanPromptCheck && mXLeanPromptCheck->isChecked());
                fixData["prompt"] = mXCurrentPrompt;
                fixData["model"] = fixModel;
                fixData["sys_msgs"] = QJsonArray::fromStringList(mFixSysMsgs);

                QPointer<Document> failedDoc = mXStreamDoc;
                const int failedStart = mXStreamOuterStart;
                const int failedLen = mXStreamOuterLen;
                mXStreamDoc = nullptr;
                mXStreamOuterStart = -1;
                mXStreamBlockStart = -1;
                mXStreamBlockLen = 0;
                mXStreamOuterLen = 0;

                mXFallbackInFlight = true;
                updateCancelButtonState();
                flashFailedBlockRedAndRemove(failedDoc, failedStart, failedLen, [this, fixData, candidateCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts, applyFallbackNow, fixModel]() {
                    mXFallbackInFlight = false;
                    processXInstantRagQueue();
                    Document* previewDoc = Main::instance()->documentManager()->activeDocument();
                    const int previewIdx = (previewDoc && promptNavBar()) ? promptNavBar()->nextInteractionIndex(previewDoc) : 1;
                    const QString previewHeader = PromptNavBar::formatHeaderComment(mode, previewIdx, mXCurrentPrompt, fixModel);
                    beginStreamTarget(StreamTarget::Code, nullptr, previewHeader, true);

                    runBackendCommand("fix", fixData, [this, candidateCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts, applyFallbackNow](const QJsonObject& fixResult) {
                        QString fixedCode = fixResult["code"].toString();
                        if (fixedCode.trimmed().isEmpty()) {
                            clearActiveStreamPreview();
                            mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[AUTO-FIX \xE2\x9C\x96 #%1/%2]</span> Fix pipeline returned empty code.")
                                .arg(nextAttempt).arg(maxFixAttempts));
                            if (nextAttempt < maxFixAttempts) {
                                validateAndCommitOrFixXAppend(candidateCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts);
                            } else {
                                applyFallbackNow();
                            }
                            return;
                        }
                        if (Document* doc = Main::instance()->documentManager()->activeDocument()) {
                            const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
                            const QString usedModel = mXCurrentModel.isEmpty() ? effectiveXAppendModelKey(mode) : mXCurrentModel;
                            const QString headerLine = PromptNavBar::formatHeaderComment(mode, navIdx, mXCurrentPrompt, usedModel);
                            const QString trimmedFixed = fixedCode.trimmed();
                            const QString blockWithHeader = trimmedFixed.startsWith(QStringLiteral("/// "))
                                ? trimmedFixed
                                : (headerLine + QStringLiteral("\n") + trimmedFixed);
                            int blockLen = 0;
                            int outerStart = -1;
                            int outerLen = 0;
                            int blockStart = commitStreamedCodeBlock(doc, blockWithHeader, true, blockLen, &outerStart, &outerLen);
                            mXStreamDoc = doc;
                            mXStreamOuterStart = outerStart;
                            mXStreamBlockStart = blockStart;
                            mXStreamBlockLen = blockLen;
                            mXStreamOuterLen = outerLen;
                        } else {
                            clearActiveStreamPreview();
                        }
                        validateAndCommitOrFixXAppend(fixedCode, mode, okTag, fallbackCode, nextAttempt, maxFixAttempts);
                    });
                });
                return;
            }

            applyFallbackNow();
            return;
        }

        if (fixAttempt > 0) {
            mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[VAL-SERVER \xE2\x9C\x94]</span> Parallel server verified %1 block after Auto-Fix #%2/%3!")
                .arg(mode.toUpper()).arg(fixAttempt).arg(maxFixAttempts));
            if (mValServerStatusLabel) {
                mValServerStatusLabel->setText(tr("\xE2\x9C\x94 Fixed #%1 (57111)").arg(fixAttempt));
            }
        } else {
            mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[VAL-SERVER \xE2\x9C\x94]</span> Parallel server verified %1 block").arg(mode.toUpper()));
        }

        mXLastInsertedChunk.clear();
        mXLastNavEntryId = 0;
        mXLastNavDoc = nullptr;
        Document* doc = Main::instance()->documentManager()->activeDocument();
        if (doc) {
            const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
            const QString usedModel = mXCurrentModel.isEmpty() ? effectiveXAppendModelKey(mode) : mXCurrentModel;
            const QString headerLine = PromptNavBar::formatHeaderComment(mode, navIdx, mXCurrentPrompt, usedModel);
            const QString trimmedCandidate = candidateCode.trimmed();
            const QString blockWithHeader = trimmedCandidate.startsWith(QStringLiteral("/// "))
                ? trimmedCandidate
                : (headerLine + QStringLiteral("\n") + trimmedCandidate);

            int codeStartPos = 0;
            QString insertedCodeChunk;
            if (mXStreamDoc == doc && mXStreamBlockStart >= 0 && mXStreamBlockLen > 0) {
                codeStartPos = mXStreamBlockStart;
                QTextDocument* td = doc->textDocument();
                const int maxPos = qMax(0, td->characterCount() - 1);
                const int s = qBound(0, mXStreamOuterStart, maxPos);
                const int e = qBound(s, mXStreamOuterStart + mXStreamOuterLen, maxPos);
                QTextCursor readCursor(td);
                readCursor.setPosition(s);
                readCursor.setPosition(e, QTextCursor::KeepAnchor);
                insertedCodeChunk = readCursor.selectedText().replace(QChar::ParagraphSeparator, QLatin1Char('\n'));
            } else {
                QTextCursor cursor(doc->textDocument());
                QString docText = doc->textDocument()->toPlainText();
                int historyIdx = docText.lastIndexOf("//History.end;");
                if (historyIdx != -1) {
                    cursor.setPosition(historyIdx);
                    codeStartPos = historyIdx;
                    insertedCodeChunk = blockWithHeader + "\n\n";
                    cursor.insertText(insertedCodeChunk);
                } else {
                    cursor.movePosition(QTextCursor::End);
                    codeStartPos = cursor.position() + 2;
                    insertedCodeChunk = "\n\n" + blockWithHeader;
                    cursor.insertText(insertedCodeChunk);
                }
            }
            mXStreamDoc = nullptr;
            mXStreamOuterStart = -1;
            mXStreamBlockStart = -1;
            mXStreamBlockLen = 0;
            mXStreamOuterLen = 0;
            mXLastNavDoc = doc;
            mXLastNavEntryId = registerPromptNavBlock(doc, mode, mXCurrentPrompt, codeStartPos, blockWithHeader, usedModel);

            // Volume quiet lines injection
            QRegularExpression ndefRx("Ndef\\(\\s*\\\\(\\w+)\\s*,");
            QRegularExpressionMatchIterator it = ndefRx.globalMatch(candidateCode);
            QStringList ndefNames;
            while (it.hasNext()) {
                QRegularExpressionMatch match = it.next();
                QString name = match.captured(1);
                if (!ndefNames.contains(name))
                    ndefNames.append(name);
            }
            QString quietLines;
            if (!ndefNames.isEmpty()) {
                quietLines = "// --- Quiet new textures (uncomment to reduce volume to ~1/10) ---\n";
                for (const QString& name : ndefNames) {
                    quietLines += QString("//Ndef(\\%1).set(\\amp, 0.03);\n").arg(name);
                }
                quietLines += "\n";
                
                QTextCursor endCursor(doc->textDocument());
                QString updatedText = doc->textDocument()->toPlainText();
                int quietIdx = updatedText.lastIndexOf("//History.end;");
                if (quietIdx != -1) {
                    endCursor.setPosition(quietIdx);
                    endCursor.insertText(quietLines);
                } else {
                    endCursor.movePosition(QTextCursor::End);
                    endCursor.insertText(quietLines);
                }
            }
            mXLastInsertedChunk = insertedCodeChunk + quietLines;

            mLastEvaluatedCode = candidateCode;
            mLastStackTrace.clear();
            updateLatestBlockFields();
            if (mode == QStringLiteral("design") && mXDesignMidiCombo) {
                applySelectedDesignMidiToLang(mXDesignMidiCombo->currentData().toString());
            }
            evaluateCodeBlocks(candidateCode);
            emit xAppendEvaluated(mode, navIdx, candidateCode);
            double totalSec = finishXPromptTimer(QStringLiteral("#2ecc71"));
            mFullStatusText = tr("Cross-Append (%1) validated + auto-evaluated (%2s)").arg(mode).arg(totalSec, 0, 'f', 1);
            mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>%1</span> <span style='color:#7fb3d5;'>[%2]</span> Code inserted (%3 chars) + auto-evaluated on main server <span style='color:#2ecc71; font-weight:bold;'>(%4s)</span>")
                .arg(okTag, usedModel.toHtmlEscaped()).arg(candidateCode.length()).arg(totalSec, 0, 'f', 1));
            mStatusBtn->setText(mFullStatusText);

            mXErrorCheckInFlight = true;
            mXCurrentCandidateCode = candidateCode;
            mXCurrentMode = mode;
            mXCurrentOkTag = okTag;
            mXCurrentFixAttempt = fixAttempt;
            mXCurrentMaxFixAttempts = maxFixAttempts;
            mWaitingForErrorCheck = true;
            mErrorCheckTimer->start(350);
            updateCancelButtonState();
        } else {
            finishXPromptTimer(QStringLiteral("#e74c3c"));
            mXAutoAppendLog->append("<span style='color:#e74c3c;'>[ERROR]</span> No active document");
            mStatusBtn->setText(mFullStatusText);
            mXErrorCheckInFlight = false;
            processXAppendQueue();
            updateCancelButtonState();
        }
    });
}

void AiAssistWidget::processXAppendQueue(bool logIfBusy) {
    updateCancelButtonState();

    // 1. Drain any already-completed parallel API blocks waiting for the short validation/eval window
    drainPendingXCommits();

    if (mXAppendQueue.isEmpty()) {
        return;
    }
    if (!mDaemonReady || mCurrentProcess != nullptr) {
        return;
    }

    // 2. Two-Lane Parallel Dispatcher (Heavy Lane: compose/design/generate | Fast Lane: append)
    // Scan mXAppendQueue in FIFO order and dispatch the first eligible job for each free lane.
    bool dispatchedAny = false;
    while (!mXAppendQueue.isEmpty()) {
        int chosenIdx = -1;
        for (int i = 0; i < mXAppendQueue.size(); ++i) {
            const XAppendJob& candidate = mXAppendQueue.at(i);
            if (candidate.kind == XJobKind::ValidationRag) {
                if (!mDaemonBusy && mParallelJobs.isEmpty() && !mValidationBusy
                    && !mXFallbackInFlight && !mXErrorCheckInFlight && !mWaitingForErrorCheck) {
                    chosenIdx = i;
                    break;
                }
            } else if (candidate.autoSwitch) {
                if (!mDaemonBusy && !mValidationBusy && !mXFallbackInFlight
                    && !mXErrorCheckInFlight && !mWaitingForErrorCheck) {
                    chosenIdx = i;
                    break;
                }
            } else if (isXAppendLaneFree(candidate.mode) && !mXInstantRagInFlight && !mXFallbackInFlight) {
                chosenIdx = i;
                break;
            }
        }
        if (chosenIdx < 0) {
            break;
        }
        XAppendJob job = mXAppendQueue.takeAt(chosenIdx);
        dispatchedAny = true;
        if (job.kind == XJobKind::ValidationRag)
            submitXRagValidation(job.prompt, job.mode, job.enqueuedAtMs);
        else if (job.autoSwitch)
            classifyAndSubmitCrossAppend(job.prompt, job.mode, job.kind == XJobKind::ValidationSend, job.enqueuedAtMs);
        else
            submitCrossAppendForBlock(job.prompt, job.mode, job.kind == XJobKind::ValidationSend, job.enqueuedAtMs);
    }

    if (!dispatchedAny && logIfBusy && !mXAppendQueue.isEmpty()) {
        mXAutoAppendLog->append(QString("<span style='color:#888;'>[WAIT]</span> Lane(s) busy (%1 active), %2 block(s) queued")
            .arg(mParallelJobs.size() + (mDaemonBusy ? 1 : 0))
            .arg(mXAppendQueue.size()));
    }
    updateCancelButtonState();
}

// --- Cross-Append validation buttons (Send / RAG / P presets) ---

QString AiAssistWidget::xTestPromptsFilePath() const {
    QDir scriptDir(QFileInfo(backendScriptPath()).absolutePath());
    return scriptDir.filePath("xappend_test_prompts.json");
}

QString AiAssistWidget::xCorpusFilePath() const {
    QDir scriptDir(QFileInfo(backendScriptPath()).absolutePath());
    QString p200 = scriptDir.filePath("test-prompts/ptbr_xappend_corpus_200.json");
    if (QFileInfo::exists(p200))
        return p200;
    return scriptDir.filePath("test-prompts/ptbr_xappend_corpus_80.json");
}

bool AiAssistWidget::loadXCorpusFragments() {
    if (!mXCorpusFragments.isEmpty())
        return true;

    const QString path = xCorpusFilePath();
    QFile f(path);
    if (!f.exists() || !f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QMessageBox::warning(this, tr("Corpus Not Found"),
                             tr("Could not open corpus file:\n%1").arg(path));
        return false;
    }

    QJsonParseError err;
    QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) {
        QMessageBox::warning(this, tr("Invalid Corpus"),
                             tr("Could not parse corpus JSON (%1):\n%2").arg(path, err.errorString()));
        return false;
    }

    const QJsonArray arr = doc.object().value("fragments").toArray();
    for (const QJsonValue& v : arr) {
        if (!v.isObject()) continue;
        const QJsonObject obj = v.toObject();
        if (!obj.value("text").toString().trimmed().isEmpty())
            mXCorpusFragments.append(obj);
    }
    if (mXCorpusFragments.isEmpty()) {
        QMessageBox::warning(this, tr("Empty Corpus"),
                             tr("No valid fragments found in:\n%1").arg(path));
        return false;
    }
    return true;
}

void AiAssistWidget::loadXTestPrompts() {
    // Seed defaults so every button is usable out of the box
    const QString defaultPrompt = QString::fromUtf8("Um oceano \xC3\xA9 um grande corpo de \xC3\xA1gua");
    for (const QString& kind : { QStringLiteral("send"), QStringLiteral("rag") })
        for (const QString& mode : { QStringLiteral("append"), QStringLiteral("compose"),
                                     QStringLiteral("design"), QStringLiteral("generate") })
            mXTestPrompts.insert(kind + "_" + mode, defaultPrompt);

    QFile f(xTestPromptsFilePath());
    if (!f.exists() || !f.open(QIODevice::ReadOnly | QIODevice::Text))
        return;
    QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) return;
    QJsonObject obj = doc.object();
    for (auto it = obj.begin(); it != obj.end(); ++it)
        mXTestPrompts.insert(it.key(), it.value().toString());
}

void AiAssistWidget::saveXTestPrompts() {
    QJsonObject obj;
    for (auto it = mXTestPrompts.constBegin(); it != mXTestPrompts.constEnd(); ++it)
        obj[it.key()] = it.value();
    QFile f(xTestPromptsFilePath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    } else {
        QMessageBox::warning(this, tr("Save Failed"),
                             tr("Could not write preset prompts to:\n%1").arg(xTestPromptsFilePath()));
    }
}

QWidget* AiAssistWidget::createXTestCell(const QString& kind, const QString& mode, const QString& label) {
    QWidget* cell = new QWidget;
    QHBoxLayout* h = new QHBoxLayout(cell);
    h->setContentsMargins(0, 0, 0, 0);
    h->setSpacing(2);

    const QString key = kind + "_" + mode;

    if (kind == "send") {
        QPushButton* pBtn = new QPushButton(tr("P"));
        pBtn->setFixedWidth(18);
        pBtn->setStyleSheet("QPushButton { padding: 1px 2px; font-size: 9px; }");
        pBtn->setToolTip(tr("Edit the preset validation prompt for \"%1\"").arg(label));
        connect(pBtn, &QPushButton::clicked, this, [this, key]() { onXTestPresetClicked(key); });
        h->addWidget(pBtn);

        QPushButton* diceBtn = new QPushButton(QString::fromUtf8("\xF0\x9F\x8E\xB2"));
        diceBtn->setFixedWidth(20);
        diceBtn->setStyleSheet("QPushButton { padding: 1px 0px; font-size: 10px; }");
        diceBtn->setToolTip(tr("Pick a random prompt from the corpus for \"%1\"").arg(label));
        connect(diceBtn, &QPushButton::clicked, this, [this, key]() { onXTestRandomCorpusClicked(key); });
        h->addWidget(diceBtn);
    }

    QPushButton* actBtn = new QPushButton(label);
    if (kind == "send") {
        actBtn->setStyleSheet("QPushButton { padding: 2px 4px; font-size: 10px; }");
        actBtn->setToolTip(tr("Send the \"P\" preset through the %1 cross-append flow (as if dictated)")
                               .arg(xModeLabel(mode)));
        connect(actBtn, &QPushButton::clicked, this, [this, mode]() { onXTestSendClicked(mode); });
    } else {
        actBtn->setObjectName(QStringLiteral("xInstantRagBtn_") + mode);
        actBtn->setStyleSheet(
            "QPushButton { padding: 2px 5px; font-size: 10px; font-weight: bold; "
            "border: 1px solid #8e44ad; border-radius: 3px; background-color: rgba(155, 89, 182, 0.16); }"
            "QPushButton:hover { background-color: rgba(155, 89, 182, 0.30); }"
            "QPushButton:pressed { background-color: rgba(155, 89, 182, 0.45); }");
        actBtn->setToolTip(
            tr("Instant performance trigger: insert the RAG equivalent of the last sent prompt from failsafe-%2.scd "
               "(or a random unused %1 block if no prompt has been sent yet), verified on the Validation Server.\n"
               "Walks to the next ranked RAG candidate instead of repeating blocks, retries on validation failure "
               "(flagging broken blocks for Dirty RAG at shutdown), and falls back to Append KB if exhausted.")
                .arg(xModeLabel(mode), mode));
        connect(actBtn, &QPushButton::clicked, this, [this, mode]() { onXTestRagClicked(mode); });
    }
    h->addWidget(actBtn, 1);
    return cell;
}

void AiAssistWidget::onXTestPresetClicked(const QString& key) {
    QString kind = key.section('_', 0, 0);
    QString mode = key.section('_', 1);
    QString title = QString("%1 %2").arg(kind == "rag" ? "RAG" : "Send", xModeLabel(mode));

    QDialog dlg(this);
    dlg.setWindowTitle(tr("Preset Prompt — %1").arg(title));
    dlg.resize(460, 220);
    QVBoxLayout* v = new QVBoxLayout(&dlg);
    v->addWidget(new QLabel(tr("Validation prompt for \"%1\":").arg(title)));
    QPlainTextEdit* edit = new QPlainTextEdit;
    edit->setPlainText(mXTestPrompts.value(key));
    v->addWidget(edit, 1);

    QHBoxLayout* btns = new QHBoxLayout;
    btns->addStretch();
    QPushButton* cancelBtn = new QPushButton(tr("Cancel"));
    QPushButton* saveBtn = new QPushButton(tr("Save"));
    saveBtn->setDefault(true);
    btns->addWidget(cancelBtn);
    btns->addWidget(saveBtn);
    v->addLayout(btns);
    connect(cancelBtn, &QPushButton::clicked, &dlg, &QDialog::reject);
    connect(saveBtn, &QPushButton::clicked, &dlg, &QDialog::accept);

    if (dlg.exec() == QDialog::Accepted) {
        mXTestPrompts.insert(key, edit->toPlainText().trimmed());
        saveXTestPrompts();
        mXAutoAppendLog->append(QString("<span style='color:#9b59b6;'>[VALIDATION]</span> Preset for %1 saved")
                                    .arg(title.toHtmlEscaped()));
    }
}

void AiAssistWidget::onXTestRandomCorpusClicked(const QString& key) {
    if (!loadXCorpusFragments())
        return;

    const int idx = QRandomGenerator::global()->bounded(mXCorpusFragments.size());
    const QJsonObject frag = mXCorpusFragments.at(idx);
    const QString text = frag.value("text").toString().trimmed();
    const int id = frag.value("id").toInt();
    QString genre = frag.value("textual_genre").toString();
    if (genre.isEmpty())
        genre = frag.value("category").toString();
    const QString source = frag.value("source").toString();

    mXTestPrompts.insert(key, text);
    saveXTestPrompts();

    const QString mode = key.section('_', 1);
    const QString title = QString("Send %1").arg(xModeLabel(mode));
    mXAutoAppendLog->append(
        QString("<span style='color:#9b59b6;'>[RANDOM PRESET]</span> %1 \u2192 #%2 [%3] (%4): <span style='color:#ddd;'>%5</span>")
            .arg(title.toHtmlEscaped())
            .arg(id)
            .arg(genre.toHtmlEscaped())
            .arg(source.toHtmlEscaped())
            .arg(text.left(90).toHtmlEscaped()));
}

void AiAssistWidget::appendXHistoryBlock(const QString& block) {
    // Same history formatting as a dictation_final block on the X-Append tab.
    // Preserve any active live dictation preview by temporarily detaching and re-anchoring it.
    const bool hadLivePreview = (mLiveDictationActive && mLiveDictationEditor == mXPrompt && mLiveDictationAnchorPos >= 0);
    QString savedDisplayed, savedTarget;
    bool savedFinalizing = false;
    if (hadLivePreview) {
        savedDisplayed = mLiveDictationDisplayedText;
        savedTarget = mLiveDictationTargetText;
        savedFinalizing = mLiveDictationFinalizing;
        clearLiveDictationPreview();
    }

    ++mXDictationBlockIndex;
    QString current = mXPrompt->toPlainText();
    if (!current.isEmpty())
        current += QString("\n%1) \u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\u2014\n").arg(mXDictationBlockIndex);
    current += block;
    mXPrompt->setPlainText(current);
    QTextCursor cursor = mXPrompt->textCursor();
    cursor.movePosition(QTextCursor::End);
    mXPrompt->setTextCursor(cursor);

    if (hadLivePreview) {
        mLiveDictationEditor = mXPrompt;
        mLiveDictationAnchorPos = mXPrompt->toPlainText().length();
        mLiveDictationActive = true;
        mLiveDictationDisplayedText = savedDisplayed;
        mLiveDictationTargetText = savedTarget;
        mLiveDictationFinalizing = savedFinalizing;
        renderLiveDictationPreview();
    }
}

void AiAssistWidget::onXTestSendClicked(const QString& mode) {
    if (!mDaemonReady) {
        QMessageBox::warning(this, tr("Not Ready"), tr("The AI daemon is not ready yet. Please wait."));
        return;
    }
    const bool autoSwitch = (mXAutoSwitchCheck && mXAutoSwitchCheck->isChecked());
    if (autoSwitch) {
        if (!hasApiKeyForModel(QStringLiteral("openrouter:~typesafe/jev-latest"))) {
            QMessageBox::warning(this, tr("Missing API Key"),
                                 tr("No OpenRouter API key found for Jev (Auto Switch Case). Please configure OPENROUTER_API_KEY in the API settings."));
            return;
        }
    } else {
        const QString targetModel = effectiveXAppendModelKey(mode);
        if (!hasApiKeyForModel(targetModel)) {
            QMessageBox::warning(this, tr("Missing API Key"),
                                 tr("No API key found for %1. Please configure it in the API settings.").arg(targetModel));
            return;
        }
    }
    QString prompt = mXTestPrompts.value("send_" + mode).trimmed();
    if (prompt.isEmpty()) {
        QMessageBox::information(this, tr("Empty Preset"),
                                 tr("The \"P\" preset for Send %1 is empty.").arg(xModeLabel(mode)));
        return;
    }
    if (!prompt.trimmed().isEmpty()) {
        mXLastSentPrompt = prompt.trimmed();
    }
    appendXHistoryBlock(prompt);
    mXAutoAppendLog->append(QString("<span style='color:#9b59b6;'>[VALIDATION #%1] Send %2 enqueued%3:</span> <span style='color:#ddd;'>%4</span>")
        .arg(mXDictationBlockIndex)
        .arg(xModeLabel(mode))
        .arg(autoSwitch ? QStringLiteral(" (Auto Switch)") : QString())
        .arg(prompt.left(100).toHtmlEscaped()));
    mXAppendQueue.enqueue({ prompt, mode, XJobKind::ValidationSend, QDateTime::currentMSecsSinceEpoch(), autoSwitch });
    processXAppendQueue(true);
}

void AiAssistWidget::onXTestRagClicked(const QString& mode) {
    if (!mDaemonReady || !mDaemonProcess || mDaemonProcess->state() != QProcess::Running) {
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(QString("<span style='color:#f39c12;'>[INSTANT %1]</span> AI daemon not ready yet.")
                                        .arg(mode.toUpper()));
        }
        return;
    }
    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    mXInstantRagQueue.enqueue({ mode, nowMs });
    if (mXInstantRagQueue.size() > 1 || mXInstantRagInFlight || mValidationBusy) {
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(
                QString("<span style='color:#9b59b6;'>[INSTANT \xE2\x9A\xA1 %1]</span> Queued next (%2 pending)")
                    .arg(mode.toUpper())
                    .arg(mXInstantRagQueue.size()));
        }
    }
    processXInstantRagQueue();
}

void AiAssistWidget::processXInstantRagQueue() {
    if (mXInstantRagQueue.isEmpty())
        return;
    if (mXInstantRagInFlight || mXFallbackInFlight)
        return;
    if (!mDaemonReady || !mDaemonProcess || mDaemonProcess->state() != QProcess::Running)
        return;

    InstantRagTrigger req = mXInstantRagQueue.dequeue();
    mXInstantRagInFlight = true;
    runInstantRagTrigger(req.mode, req.triggeredAtMs, 0, QStringList());
}

void AiAssistWidget::runInstantRagTrigger(const QString& mode, qint64 triggeredAtMs, int attempt,
                                          const QStringList& triedFingerprints) {
    constexpr int kMaxInstantRetries = 25;
    if (attempt >= kMaxInstantRetries) {
        mXInstantRagInFlight = false;
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(
                QString("<span style='color:#e74c3c;'>[INSTANT \xE2\x9A\xA1 %1]</span> Aborted after %2 failed validation retries.")
                    .arg(mode.toUpper())
                    .arg(kMaxInstantRetries));
        }
        processXInstantRagQueue();
        processXAppendQueue();
        processRagVerifyQueue();
        return;
    }

    QJsonObject data;
    data["mode"] = mode;
    if (!mXLastSentPrompt.trimmed().isEmpty()) {
        data["prompt"] = mXLastSentPrompt.trimmed();
    }
    if (!triedFingerprints.isEmpty()) {
        QJsonArray excl;
        for (const QString& fp : triedFingerprints)
            excl.append(fp);
        data["exclude_fingerprints"] = excl;
    }

    runPriorityBackendCommand("instant_rag_pick", data,
        [this, mode, triggeredAtMs, attempt, triedFingerprints](const QJsonObject& result) {
            if (result.contains("error")) {
                mXInstantRagInFlight = false;
                if (mXAutoAppendLog) {
                    mXAutoAppendLog->append(
                        QString("<span style='color:#e74c3c;'>[INSTANT \xE2\x9A\xA1 %1]</span> Backend error: %2")
                            .arg(mode.toUpper(), result["error"].toString().left(160).toHtmlEscaped()));
                }
                processXInstantRagQueue();
                return;
            }

            const QString code = result["code"].toString();
            const bool exhausted = result["exhausted"].toBool(false);
            if (exhausted || code.trimmed().isEmpty()) {
                mXInstantRagInFlight = false;
                if (mXAutoAppendLog) {
                    mXAutoAppendLog->append(
                        QString("<span style='color:#f39c12;'>[INSTANT \xE2\x9A\xA1 %1]</span> No unused blocks remaining in %1 or Append KB.")
                            .arg(mode.toUpper()));
                }
                mFullStatusText = tr("Instant %1: KB exhausted").arg(xModeLabel(mode));
                if (mStatusBtn) mStatusBtn->setText(mFullStatusText);
                processXInstantRagQueue();
                processXAppendQueue();
                processRagVerifyQueue();
                return;
            }

            const QString effectiveMode = result["effective_mode"].toString(mode);
            const bool fellBackToAppend = result["fell_back_to_append"].toBool(false);
            const QString fingerprint = result["fingerprint"].toString();
            const QString sourceFile = result["source_file"].toString();
            const QString headerPreview = result["header_preview"].toString();
            const QString rawSection = result["raw_section"].toString();
            const int remaining = result["remaining_in_mode"].toInt(0);
            const QString strategy = result["selection_strategy"].toString();
            const int ragRank = result["rag_rank"].toInt(0);

            const QString rankBadge = (strategy == QStringLiteral("rag_ranked") && ragRank > 0)
                ? QStringLiteral(" [RAG #%1]").arg(ragRank)
                : (strategy == QStringLiteral("random_no_prompt")
                    ? QStringLiteral(" [Random]")
                    : QStringLiteral(" [Next Unused]"));

            const QString modeBadge = fellBackToAppend
                ? QString("%1 \xE2\x86\x92 APPEND").arg(mode.toUpper())
                : mode.toUpper();

            if (attempt == 0 && mXAutoAppendLog) {
                mXAutoAppendLog->append(
                    QString("<span style='color:#9b59b6;'>[INSTANT \xE2\x9A\xA1 %1]%2</span> Validating <span style='color:#ddd;'>%3</span> (%4 left)...")
                        .arg(modeBadge, rankBadge, headerPreview.left(80).toHtmlEscaped())
                        .arg(remaining));
            }

            validateCodeOnParallelServer(code, effectiveMode,
                [this, mode, effectiveMode, fellBackToAppend, modeBadge, rankBadge, triggeredAtMs, attempt,
                 triedFingerprints, code, fingerprint, sourceFile, headerPreview, rawSection, remaining](
                    bool valid, const QString& valError) {
                    if (!valid) {
                        // Flag failed block for optional end-of-performance Dirty RAG labeling
                        QJsonObject dirtyData;
                        dirtyData["mode"] = effectiveMode;
                        dirtyData["requested_mode"] = mode;
                        dirtyData["fingerprint"] = fingerprint;
                        dirtyData["source_file"] = sourceFile;
                        dirtyData["header_preview"] = headerPreview;
                        dirtyData["error"] = valError.left(500);
                        dirtyData["code"] = code;
                        dirtyData["raw_section"] = rawSection;
                        runPriorityBackendCommand("record_dirty_rag", dirtyData, nullptr);

                        if (mXAutoAppendLog) {
                            mXAutoAppendLog->append(
                                QString("<span style='color:#e74c3c;'>[INSTANT \xE2\x9A\xA1 %1 \xE2\x9C\x96]</span> Validation failed (%2) \xE2\x80\x94 flagged for Dirty RAG, picking another %3 block...")
                                    .arg(modeBadge,
                                         valError.section('\n', 0, 0).left(110).toHtmlEscaped(),
                                         mode.toUpper()));
                        }

                        QStringList nextTried = triedFingerprints;
                        if (!fingerprint.isEmpty())
                            nextTried.append(fingerprint);
                        runInstantRagTrigger(mode, triggeredAtMs, attempt + 1, nextTried);
                        return;
                    }

                    const QString promptLabel = headerPreview.isEmpty()
                        ? QStringLiteral("Instant %1 KB block").arg(xModeLabel(effectiveMode))
                        : headerPreview;

                    runRagFailsafeCode(code, effectiveMode,
                        [this, mode, effectiveMode, modeBadge, rankBadge, triggeredAtMs, promptLabel, attempt, remaining]() {
                            const qint64 elapsedMs = qMax<qint64>(1, QDateTime::currentMSecsSinceEpoch() - triggeredAtMs);
                            if (mXAutoAppendLog) {
                                const QString retryNote = (attempt > 0)
                                    ? QStringLiteral(" after %1 retry").arg(attempt)
                                    : QString();
                                mXAutoAppendLog->append(
                                    QString("<span style='color:#2ecc71;'>[INSTANT \xE2\x9A\xA1 %1 \xE2\x9C\x94]%2</span> Inserted + evaluated%3: <span style='color:#ddd;'>%4</span> <span style='color:#2ecc71; font-weight:bold;'>(%5ms)</span> <span style='color:#888;'>[%6 left]</span>")
                                        .arg(modeBadge, rankBadge, retryNote, promptLabel.left(80).toHtmlEscaped())
                                        .arg(elapsedMs)
                                        .arg(remaining));
                            }
                            mFullStatusText = tr("Instant %1 applied (%2ms)").arg(xModeLabel(effectiveMode)).arg(elapsedMs);
                            if (mStatusBtn) mStatusBtn->setText(mFullStatusText);
                            mXInstantRagInFlight = false;
                            processXInstantRagQueue();
                            processXAppendQueue();
                            processRagVerifyQueue();
                        }, promptLabel);
                }, true /* highPriority */);
        });
}

void AiAssistWidget::submitXRagValidation(const QString& prompt, const QString& mode, qint64 enqueuedAtMs) {
    if (mDaemonBusy || mCurrentProcess != nullptr) {
        mXAppendQueue.prepend({ prompt, mode, XJobKind::ValidationRag, enqueuedAtMs });
        mXAutoAppendLog->append(QString("<span style='color:#888;'>[WAIT]</span> Daemon busy, %1 block(s) queued")
            .arg(mXAppendQueue.size()));
        return;
    }
    mXCurrentPrompt = prompt;
    const bool isDesignSynth = (mode == "design");
    mFullStatusText = isDesignSynth ? tr("Looking up design failsafe / synth fallback...") : tr("RAG validation lookup...");
    mStatusBtn->setText(mFullStatusText);
    const QString timerBadgeHtml = startXPromptTimer(enqueuedAtMs);
    mXAutoAppendLog->append(QString("<span style='color:#9b59b6;'>[VALIDATION - %1 %2]</span> %3 <span style='color:#ddd;'>%4: %5</span>")
        .arg(isDesignSynth ? "DESIGN FAILSAFE" : "RAG",
             mode.toUpper(),
             timerBadgeHtml,
             isDesignSynth ? "Looking up design failsafe / subtractive synth for" : "Looking up failsafe block for",
             prompt.left(100).toHtmlEscaped()));

    QJsonObject data;
    data["prompt"] = prompt;
    data["mode"] = mode;

    runBackendCommand("rag_lookup", data, [this, mode, prompt, isDesignSynth](const QJsonObject& result) {
        QString code = result["code"].toString();
        if (code.trimmed().isEmpty()) {
            finishXPromptTimer(QStringLiteral("#e74c3c"));
            mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[VALIDATION - RAG %1]</span> No fallback block found for this prompt")
                                        .arg(mode.toUpper()));
            mFullStatusText = tr("RAG validation: no match");
            mStatusBtn->setText(mFullStatusText);
            processXAppendQueue();
            return;
        }
        const bool isSubtractiveFallback = isDesignSynth && code.contains(QStringLiteral("subtractiveDesign"));
        const QString appliedKind = isSubtractiveFallback
            ? tr("randomized subtractive synth")
            : (isDesignSynth ? tr("design RAG failsafe block") : tr("RAG block"));
        mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[VALIDATION - FAILSAFE %1]</span> Clearing layers and applying %2 (%3 chars)...")
                                    .arg(mode.toUpper(), appliedKind)
                                    .arg(code.length()));
        runRagFailsafeCode(code, mode, [this, mode, isDesignSynth, isSubtractiveFallback]() {
            double totalSec = finishXPromptTimer(QStringLiteral("#2ecc71"));
            const QString doneKind = isSubtractiveFallback
                ? tr("Randomized subtractive synth")
                : (isDesignSynth ? tr("Design RAG failsafe block") : tr("RAG failsafe block"));
            mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[VALIDATION OK - %1]</span> %2 inserted + evaluated, composition state reset <span style='color:#2ecc71; font-weight:bold;'>(%3s)</span>")
                                        .arg(mode.toUpper(), doneKind)
                                        .arg(totalSec, 0, 'f', 1));
            mFullStatusText = isSubtractiveFallback
                ? tr("Subtractive synth fallback applied (%1s)").arg(totalSec, 0, 'f', 1)
                : tr("RAG validation applied (%1s)").arg(totalSec, 0, 'f', 1);
            mStatusBtn->setText(mFullStatusText);
            processXAppendQueue();
        }, prompt);
    });
}

void AiAssistWidget::onXDictateToggled() {
    if (!mDaemonProcess || !mDaemonReady) {
        QMessageBox::warning(this, tr("Not Ready"), tr("The AI daemon is not ready yet. Please wait."));
        mXDictateBtn->setChecked(false);
        mXDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
        return;
    }
    
    const bool autoSwitch = (mXAutoSwitchCheck && mXAutoSwitchCheck->isChecked());
    const QString targetModel = autoSwitch
        ? QStringLiteral("openrouter:~typesafe/jev-latest")
        : effectiveXAppendModelKey(currentXAppendMode());
    if (!mDictating && !hasApiKeyForModel(targetModel)) {
        QMessageBox::warning(this, tr("Missing API Key"),
                             tr("No API key found for %1. Please configure it in the API settings before starting dictation.").arg(targetModel));
        mXDictateBtn->setChecked(false);
        mXDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
        return;
    }

    if (!mDictating) {
        // Start dictation (pin routing to X-Append tab so switching tabs never drops prompts)
        mDictating = true;
        mDictationTargetIsXAppend = true;
        if (mDictateBtn && !mDictateBtn->isChecked()) {
            QSignalBlocker b(mDictateBtn);
            mDictateBtn->setChecked(true);
        }
        mXDictLangCombo->setEnabled(false);
        mXDictModelCombo->setEnabled(false);
        if (mDictLangCombo) mDictLangCombo->setEnabled(false);
        if (mDictModelCombo) mDictModelCombo->setEnabled(false);
        if (mXDictMicCombo) mXDictMicCombo->setEnabled(false);
        if (mXDictMicRefreshBtn) mXDictMicRefreshBtn->setEnabled(false);
        if (mDictMicCombo) mDictMicCombo->setEnabled(false);
        if (mDictMicRefreshBtn) mDictMicRefreshBtn->setEnabled(false);
        mFullStatusText = tr("Starting cross-append dictation...");
        mStatusBtn->setText(mFullStatusText);

        mXAutoAppendLog->append("<span style='color:#5dade2;'>[DICTATION]</span> Started");
        // Ensure performer's voice is audible through the sound system as they speak into STT
        if (mXVoiceOutBtn && !mXVoiceOutBtn->isChecked()) {
            mXVoiceOutBtn->blockSignals(true);
            mXVoiceOutBtn->setChecked(true);
            mXVoiceOutBtn->setText(tr("Voice Out: ON"));
            mXVoiceOutBtn->blockSignals(false);
            emit performerVoiceEnabledRequested(true);
            mXAutoAppendLog->append("<span style='color:#48c9b0;'>[VOICE OUT]</span> Live microphone routed to sound system (toggle 'Voice Out' to mute)");
        }

        if (!mDictationModelLoaded && !mDictationLoadingDialog) {
            mDictationLoadingDialog = new QProgressDialog(tr("Starting microphone... Please wait."), QString(), 0, 0, this);
            mDictationLoadingDialog->setWindowTitle(tr("Voice Dictation"));
            mDictationLoadingDialog->setWindowModality(Qt::WindowModal);
            mDictationLoadingDialog->setCancelButton(nullptr);
            mDictationLoadingDialog->show();
        }

        QJsonObject cmd;
        cmd["command"] = QStringLiteral("start_dictation");
        cmd["model"] = mXDictModelCombo->currentData().toString();
        cmd["language"] = mXDictLangCombo->currentData().toString();
        if (Document* doc = Main::instance()->documentManager()->activeDocument()) {
            if (!doc->filePath().isEmpty())
                cmd["active_file"] = doc->filePath();
        }
        if (mXDictMicCombo) {
            int micIdx = mXDictMicCombo->currentData().toInt();
            if (micIdx >= 0)
                cmd["input_device_index"] = micIdx;
        }
        if (mXDictNrCombo) {
            cmd["noise_reduction"] = mXDictNrCombo->currentData().toString();
        }
        QJsonDocument jsonDoc(cmd);
        mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
    } else {
        mDictating = false;
        clearLiveDictationPreview();
        if (mDictateBtn && mDictateBtn->isChecked()) {
            QSignalBlocker b(mDictateBtn);
            mDictateBtn->setChecked(false);
        }
        if (mDictateMuteBtn && mDictateMuteBtn->isChecked()) {
            QSignalBlocker b(mDictateMuteBtn);
            mDictateMuteBtn->setChecked(false);
        }
        mXDictLangCombo->setEnabled(true);
        mXDictModelCombo->setEnabled(true);
        if (mDictLangCombo) mDictLangCombo->setEnabled(true);
        if (mDictModelCombo) mDictModelCombo->setEnabled(true);
        if (mXDictMicCombo) mXDictMicCombo->setEnabled(true);
        if (mXDictMicRefreshBtn) mXDictMicRefreshBtn->setEnabled(true);
        if (mDictMicCombo) mDictMicCombo->setEnabled(true);
        if (mDictMicRefreshBtn) mDictMicRefreshBtn->setEnabled(true);
        mFullStatusText = tr("Stopping cross-append dictation...");
        mStatusBtn->setText(mFullStatusText);
        
        mXAutoAppendLog->append("<span style='color:#5dade2;'>[DICTATION]</span> Stopped");

        mXDictateMuteBtn->setChecked(false);
        mDictationMuted = false;
        // Keep already-enqueued dictation items alive so stopping dictation doesn't silently discard spoken cues
        updateCancelButtonState();

        QJsonObject cmd;
        cmd["command"] = QStringLiteral("stop_dictation");
        QJsonDocument jsonDoc(cmd);
        mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
    }
}

void AiAssistWidget::onXDictateMuteToggled() {
    if (!mDaemonProcess || !mDaemonReady) {
        mXDictateMuteBtn->setChecked(false);
        return;
    }
    mDictationMuted = mXDictateMuteBtn->isChecked();
    if (mDictateMuteBtn && mDictateMuteBtn->isChecked() != mDictationMuted) {
        QSignalBlocker b(mDictateMuteBtn);
        mDictateMuteBtn->setChecked(mDictationMuted);
    }

    QJsonObject cmd;
    cmd["command"] = QStringLiteral("mute_dictation");
    cmd["muted"] = mDictationMuted;
    QJsonDocument jsonDoc(cmd);
    mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
    
    if (mDictationMuted) {
        mXAutoAppendLog->append("<span style='color:#f39c12;'>[DICTATION]</span> Muted");
        if (mDictating) {
            mFullStatusText = tr("Dictation muted");
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet("QPushButton { color: #f39c12; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
        }
    } else {
        mXAutoAppendLog->append("<span style='color:#f39c12;'>[DICTATION]</span> Unmuted");
        if (mDictating) {
            mFullStatusText = tr("Listening...");
            mStatusBtn->setText(mFullStatusText);
            mStatusBtn->setStyleSheet("QPushButton { color: #ff4444; font-size: 10px; padding: 0px 4px; border: none; font-weight: bold; }");
        }
    }
}

void AiAssistWidget::onPerformerVoiceStateChanged(bool enabled, float volumeDb, int inputChannel) {
    if (mXVoiceOutBtn) {
        mXVoiceOutBtn->blockSignals(true);
        mXVoiceOutBtn->setChecked(enabled);
        mXVoiceOutBtn->setText(enabled ? tr("Voice Out: ON") : tr("Voice Out: OFF"));
        mXVoiceOutBtn->blockSignals(false);
    }
    if (mXVoiceVolSlider) {
        mXVoiceVolSlider->blockSignals(true);
        mXVoiceVolSlider->setValue(static_cast<int>(std::round(qBound(-60.0f, volumeDb, 12.0f) * 10.0f)));
        mXVoiceVolSlider->blockSignals(false);
    }
    if (mXVoiceDbLabel) {
        mXVoiceDbLabel->setText(volumeDb <= -59.9f
                                    ? QStringLiteral("-inf dB")
                                    : QString("%1%2 dB").arg(volumeDb > 0.05f ? "+" : "").arg(volumeDb, 0, 'f', 1));
    }
    if (mXVoiceInCombo) {
        mXVoiceInCombo->blockSignals(true);
        const int idx = mXVoiceInCombo->findData(inputChannel);
        if (idx >= 0)
            mXVoiceInCombo->setCurrentIndex(idx);
        mXVoiceInCombo->blockSignals(false);
    }
}

void AiAssistWidget::onMultitrackSessionStarted(const QString& sessionDir, qint64 startedEpochMs) {
    if (!mDaemonProcess || !mDaemonReady)
        return;
    QJsonObject cmd;
    cmd["command"] = QStringLiteral("set_voice_rec_session");
    cmd["active"] = true;
    cmd["session_dir"] = sessionDir;
    cmd["rec_start_epoch_ms"] = static_cast<double>(startedEpochMs);
    mDaemonProcess->write(QJsonDocument(cmd).toJson(QJsonDocument::Compact) + "\n");
}

void AiAssistWidget::onMultitrackSessionStopped(const QString& sessionDir) {
    if (!mDaemonProcess || !mDaemonReady)
        return;
    QJsonObject cmd;
    cmd["command"] = QStringLiteral("set_voice_rec_session");
    cmd["active"] = false;
    cmd["session_dir"] = sessionDir;
    mDaemonProcess->write(QJsonDocument(cmd).toJson(QJsonDocument::Compact) + "\n");
}

void AiAssistWidget::onDesignSynthClearedFromMixer() {
    Document* doc = Main::instance()->documentManager()->activeDocument();
    const QString activeFile = doc ? doc->filePath() : QString();

    if (!mDaemonProcess || !mDaemonReady)
        return;
    QJsonObject cmd;
    cmd["command"] = QStringLiteral("clear_design_state");
    cmd["active_file"] = activeFile;
    mDaemonProcess->write(QJsonDocument(cmd).toJson(QJsonDocument::Compact) + "\n");
}

// --- Fix tab handler ---

void AiAssistWidget::onFixClicked() {
    QString block = mFixBlock->toPlainText().trimmed();
    QString error = mFixStackTrace->toPlainText().trimmed();
    if (block.isEmpty()) return;

    QJsonObject data;
    data["block"] = block;
    data["error"] = error;
    data["model"] = currentModelKey();
    data["sys_msgs"] = QJsonArray::fromStringList(mFixSysMsgs);

    runBackendCommand("fix", data, [this, block, error](const QJsonObject& result) {
        // Replace the old block with the fixed code in the active document
        QString code = result["code"].toString();
        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                QString docText = doc->textDocument()->toPlainText();
                QString oldTrimmed = block.trimmed();
                QString newTrimmed = code.trimmed();
                int idx = docText.indexOf(oldTrimmed);
                if (idx != -1) {
                    QTextCursor cursor(doc->textDocument());
                    cursor.setPosition(idx);
                    cursor.setPosition(idx + oldTrimmed.length(), QTextCursor::KeepAnchor);
                    cursor.insertText(newTrimmed);
                    if (PromptNavBar* navBar = promptNavBar())
                        navBar->handleRangeReplaced(doc, idx, oldTrimmed.length(), newTrimmed);
                }
            }
            enqueueRagCandidate(code, error.left(120), QStringLiteral("fix"), false);
        }
        mFullStatusText = tr("Fix applied");
        mStatusBtn->setText(mFullStatusText);
    });
}

// --- Remake tab handler ---

void AiAssistWidget::onRemakeClicked() {
    QString block = mRemakeBlock->toPlainText().trimmed();
    QString prompt = mRemakePrompt->toPlainText().trimmed();
    if (block.isEmpty() || prompt.isEmpty()) return;

    QJsonObject data;
    data["block"] = block;
    data["prompt"] = prompt;
    data["model"] = currentModelKey();
    data["sys_msgs"] = QJsonArray::fromStringList(mRemakeSysMsgs);

    runBackendCommand("remake", data, [this, block, prompt](const QJsonObject& result) {
        // Replace the old block with the remade code in the active document
        QString code = result["code"].toString();
        if (!code.isEmpty()) {
            Document* doc = Main::instance()->documentManager()->activeDocument();
            if (doc) {
                QString docText = doc->textDocument()->toPlainText();
                QString oldTrimmed = block.trimmed();
                QString newTrimmed = code.trimmed();
                int idx = docText.indexOf(oldTrimmed);
                if (idx != -1) {
                    QTextCursor cursor(doc->textDocument());
                    cursor.setPosition(idx);
                    cursor.setPosition(idx + oldTrimmed.length(), QTextCursor::KeepAnchor);
                    cursor.insertText(newTrimmed);
                    if (PromptNavBar* navBar = promptNavBar())
                        navBar->handleRangeReplaced(doc, idx, oldTrimmed.length(), newTrimmed);
                }
            }
            enqueueRagCandidate(code, prompt, QStringLiteral("remake"), false);
        }
        mRemakePrompt->clear();
        mFullStatusText = tr("Block remade");
        mStatusBtn->setText(mFullStatusText);
    });
}

// --- Learn tab handler ---

void AiAssistWidget::onLearnSendClicked() {
    QString prompt = mLearnPrompt->text().trimmed();
    if (prompt.isEmpty()) return;

    // Append user message to chat history display
    mLearnChatHistory += "\n\n**You:** " + prompt;
    mLearnHistory->setPlainText(mLearnChatHistory);

    QJsonObject data;
    data["prompt"] = prompt;
    data["history"] = mLearnChatHistory;
    data["model"] = currentModelKey();
    data["sys_msgs"] = QJsonArray::fromStringList(mLearnSysMsgs);

    mLearnPrompt->clear();

    runBackendCommand("learn", data, [this](const QJsonObject& result) {
        QString response = result["response"].toString();
        mLearnChatHistory += "\n\n**Assistant:** " + response;
        mLearnHistory->setPlainText(mLearnChatHistory);
        // Scroll to bottom
        QScrollBar* scrollBar = mLearnHistory->verticalScrollBar();
        scrollBar->setValue(scrollBar->maximum());
    });
}

// --- Add to KB tab handlers ---

void AiAssistWidget::onAddKbClicked() {
    QString block = mKbBlock->toPlainText().trimmed();
    QString description = mKbDescription->toPlainText().trimmed();
    if (block.isEmpty()) return;

    QJsonObject data;
    data["block"] = block;
    data["description"] = description;

    runBackendCommand("add_kb", data, [this](const QJsonObject& result) {
        mKbDescription->clear();
        mFullStatusText = tr("Added to knowledge base");
        mStatusBtn->setText(mFullStatusText);
    });
}

void AiAssistWidget::onConsumeKbClicked() {
    QJsonObject data;

    runBackendCommand("consume_kb", data, [this](const QJsonObject& result) {
        QString status = result["status"].toString();
        if (status == "error") {
            QMessageBox::warning(this, tr("KB Ingestion Error"),
                                tr("Error: %1").arg(result["error"].toString()));
        } else {
            mFullStatusText = tr("Knowledge base re-ingested");
            mStatusBtn->setText(mFullStatusText);
        }
    });
}

// --- Prompt History ---

void AiAssistWidget::onPromptHistoryClicked() {
    QJsonObject data;
    // Use a synchronous process call for immediate UI feedback
    QProcess proc;
    proc.setWorkingDirectory(QFileInfo(backendScriptPath()).absolutePath());
    QStringList args;

    // Write JSON payload with active_file to temp file
    QTemporaryFile tempFile(QDir::tempPath() + "/sc-ai-XXXXXX.json");
    tempFile.setAutoRemove(true);
    if (!tempFile.open()) return;
    QJsonObject payload = basePayload();
    tempFile.write(QJsonDocument(payload).toJson(QJsonDocument::Compact));
    tempFile.close();

    args << backendScriptPath() << "get_prompt_history" << tempFile.fileName();
    proc.start(pythonPath(), args);
    proc.waitForFinished(5000);

    QByteArray output = proc.readAllStandardOutput();
    QJsonDocument doc = QJsonDocument::fromJson(output);
    if (doc.isNull() || !doc.isObject()) {
        QMessageBox::information(this, tr("Prompt History"), tr("No session data available yet."));
        return;
    }

    QJsonObject result = doc.object();
    QJsonArray entries = result["entries"].toArray();
    if (entries.isEmpty()) {
        QMessageBox::information(this, tr("Prompt History"), tr("No interactions recorded in this session yet."));
        return;
    }

    // Build a formatted HTML view
    QString html = "<html><body style='font-family: Segoe UI, sans-serif; font-size: 10pt;'>";
    html += "<h2>Session Prompt History</h2>";

    for (int i = 0; i < entries.size(); ++i) {
        QJsonObject entry = entries[i].toObject();
        QString timestamp = entry["timestamp"].toString();
        QString command = entry["command"].toString();
        QString model = entry["model"].toString();
        QString userPrompt = entry["user_prompt"].toString();
        QString response = entry["response"].toString();

        // Truncate very long fields for readability
        if (userPrompt.length() > 800)
            userPrompt = userPrompt.left(800) + "\n...";
        if (response.length() > 1200)
            response = response.left(1200) + "\n...";

        // Escape HTML
        userPrompt = userPrompt.toHtmlEscaped().replace("\n", "<br>");
        response = response.toHtmlEscaped().replace("\n", "<br>");

        html += QString(
            "<div style='margin-bottom: 16px; padding: 10px; "
            "border: 1px solid #444; border-radius: 6px; background: #2a2a2a;'>"
            "<div style='color: #aaa; font-size: 9pt;'>%1 &nbsp;|&nbsp; "
            "<span style='color: #6db3f2; font-weight: bold;'>%2</span> &nbsp;|&nbsp; %3</div>"
            "<div style='margin-top: 8px; color: #e0e0e0;'><b>Prompt:</b><br>"
            "<span style='color: #ccc;'>%4</span></div>"
            "<div style='margin-top: 8px; color: #e0e0e0;'><b>Response:</b><br>"
            "<pre style='white-space: pre-wrap; color: #b5cea8; background: #1e1e1e; "
            "padding: 6px; border-radius: 4px; font-size: 9pt;'>%5</pre></div>"
            "</div>"
        ).arg(timestamp, command, model, userPrompt, response);
    }

    html += "</body></html>";

    // Show in a dialog
    QDialog dlg(this);
    dlg.setWindowTitle(tr("Prompt History — %1 interactions").arg(entries.size()));
    dlg.resize(700, 500);
    QVBoxLayout* layout = new QVBoxLayout(&dlg);

    QTextBrowser* browser = new QTextBrowser;
    browser->setHtml(html);
    browser->setOpenExternalLinks(false);
    layout->addWidget(browser);

    QPushButton* closeBtn = new QPushButton(tr("Close"));
    connect(closeBtn, &QPushButton::clicked, &dlg, &QDialog::accept);
    layout->addWidget(closeBtn);

    dlg.exec();
}

void AiAssistWidget::handleIdeShutdown() {
    // 1. Flush any candidate still waiting in the post-evaluation 250ms/350ms error-check window
    if (mErrorCheckTimer && mErrorCheckTimer->isActive()) {
        mErrorCheckTimer->stop();
    }
    mWaitingForErrorCheck = false;
    if (mXErrorCheckInFlight && !mXCurrentCandidateCode.trimmed().isEmpty()) {
        mRagVerifyQueue.enqueue({ mXCurrentCandidateCode, mXCurrentPrompt, mXCurrentMode, true });
        mXCurrentCandidateCode.clear();
    }
    mXErrorCheckInFlight = false;
    if (!mPendingAppendRagCode.trimmed().isEmpty()) {
        mRagVerifyQueue.enqueue({ mPendingAppendRagCode, mPendingAppendRagPrompt, QStringLiteral("append"), false });
        mPendingAppendRagCode.clear();
        mPendingAppendRagPrompt.clear();
    }

    // 2. If the daemon is idle and we have queued RAG candidates not yet verified, give the async
    //    verification pipeline a window (up to 6s) to finish before stopping the validation server.
    if (!mDaemonBusy && mCurrentProcess == nullptr && (!mRagVerifyQueue.isEmpty() || mRagVerifyInFlight)) {
        processRagVerifyQueue();
        int drainElapsed = 0;
        while ((mRagVerifyInFlight || !mRagVerifyQueue.isEmpty()) && drainElapsed < 6000) {
            QApplication::processEvents();
            QThread::msleep(50);
            drainElapsed += 50;
        }
    }

    stopValidationServer();

    // Collect any remaining in-memory RAG candidates that did not finish async queueing before shutdown
    // so Python's `save_session_log` can verify and ingest them via headless `sclang -i scval`.
    Document* activeDoc = Main::instance()->documentManager()->activeDocument();
    QString activeFilePath = activeDoc ? activeDoc->filePath() : QString();
    QJsonArray extraRagCandidates;
    auto pushExtraCandidate = [&](const PendingRagCandidate& cand) {
        if (cand.code.trimmed().isEmpty()) return;
        QJsonObject cObj;
        cObj["code"] = cand.code;
        cObj["prompt"] = cand.prompt;
        cObj["hint_mode"] = cand.hintMode.isEmpty() ? QStringLiteral("append") : cand.hintMode;
        cObj["val_server_verified"] = cand.alreadyValidatedGate1;
        cObj["active_file"] = activeFilePath;
        extraRagCandidates.append(cObj);
    };
    if (mRagVerifyInFlight && !mActiveRagCandidate.code.trimmed().isEmpty()) {
        pushExtraCandidate(mActiveRagCandidate);
        mActiveRagCandidate = PendingRagCandidate();
        mRagVerifyInFlight = false;
    }
    while (!mRagVerifyQueue.isEmpty()) {
        pushExtraCandidate(mRagVerifyQueue.dequeue());
    }

    // Auto-save session state for the current file before shutdown
    if (activeDoc) {
        saveSessionFor(activeDoc);
    }

    QString backendScript = backendScriptPath();
    QString scriptDir = QFileInfo(backendScript).absolutePath();
    QString pendingPath = scriptDir + "/use-logs/.pending_fixes.json";
    bool processFixes = false;

    if (QFile::exists(pendingPath)) {
        QMessageBox::StandardButton res = QMessageBox::question(
            nullptr,
            tr("Offline Learnings pending"),
            tr("Do you want this session's fixes to be processed and incorporated into the system improvements logic?\n\n(This will run before closing.)"),
            QMessageBox::Yes | QMessageBox::No,
            QMessageBox::Yes
        );
        processFixes = (res == QMessageBox::Yes);
    }

    QString pendingRagPath = scriptDir + "/use-logs/.pending_rag_blocks.json";
    bool processRagBlocks = false;
    QJsonArray arr;
    if (QFile::exists(pendingRagPath)) {
        QFile ragFile(pendingRagPath);
        if (ragFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            QJsonDocument ragDoc = QJsonDocument::fromJson(ragFile.readAll());
            ragFile.close();
            if (ragDoc.isArray()) {
                arr = ragDoc.array();
            }
        }
    }
    const int pendingFileCount = arr.size();
    for (const QJsonValue& ev : extraRagCandidates) {
        QJsonObject eObj = ev.toObject();
        QJsonObject synthetic;
        synthetic["detected_mode"] = eObj["hint_mode"].toString("append");
        synthetic["prompt"] = eObj["prompt"].toString("");
        synthetic["num_exec_blocks"] = 1;
        synthetic["num_chunks"] = qMax(1, (eObj["code"].toString().length() + 3599) / 3600);
        synthetic["char_count"] = eObj["code"].toString().length();
        synthetic["val_server_verified"] = eObj["val_server_verified"].toBool(false);
        synthetic["source_file"] = QFileInfo(eObj["active_file"].toString()).fileName();
        arr.append(synthetic);
    }

    QJsonArray selectedRagHashes;
    QJsonArray selectedRagIndices;
    QJsonArray filteredExtraRagCandidates;
    bool hasExplicitRagSelection = false;

    if (!arr.isEmpty()) {
        const bool canUseWarmDaemon = (mDaemonProcess && mDaemonProcess->state() == QProcess::Running && mDaemonReady && !mDaemonBusy);
        const bool hasVectorDb = QDir(scriptDir + "/vectordb_knowledge_base").exists();

        QDialog ragDlg;
        ragDlg.setWindowTitle(tr("Feed Failsafe RAGs"));
        ragDlg.resize(640, 460);

        QVBoxLayout* dlgLayout = new QVBoxLayout(&ragDlg);
        QLabel* headerLbl = new QLabel(
            tr("Select which validation-verified blocks from this session should feed the failsafe RAGs:"),
            &ragDlg
        );
        headerLbl->setWordWrap(true);
        dlgLayout->addWidget(headerLbl);

        QHBoxLayout* selBtnRow = new QHBoxLayout;
        QPushButton* selectAllBtn = new QPushButton(tr("Select All"), &ragDlg);
        QPushButton* deselectAllBtn = new QPushButton(tr("Deselect All"), &ragDlg);
        selBtnRow->addWidget(selectAllBtn);
        selBtnRow->addWidget(deselectAllBtn);
        selBtnRow->addStretch();
        dlgLayout->addLayout(selBtnRow);

        QListWidget* blockList = new QListWidget(&ragDlg);
        blockList->setAlternatingRowColors(true);
        blockList->setSelectionMode(QAbstractItemView::NoSelection);
        blockList->setMinimumHeight(180);

        for (int i = 0; i < arr.size(); ++i) {
            QJsonObject obj = arr[i].toObject();
            QString m = obj["detected_mode"].toString("append").toUpper();
            QString promptStr = obj["prompt"].toString().simplified();
            QString snippet = promptStr.isEmpty() ? tr("Session block #%1").arg(i + 1) : promptStr;
            if (snippet.length() > 72) {
                snippet = snippet.left(69) + "...";
            }
            int nExec = obj["num_exec_blocks"].toInt(1);
            double kb = obj["char_count"].toInt(0) / 1024.0;
            bool verified = obj["val_server_verified"].toBool(false);

            QString itemLabel = tr("[%1] %2  (%3 exec, %4 KB, %5)")
                .arg(m)
                .arg(snippet)
                .arg(nExec)
                .arg(QString::number(kb, 'f', 1))
                .arg(verified ? tr("Verified") : tr("Pending Val"));

            QListWidgetItem* item = new QListWidgetItem(itemLabel, blockList);
            item->setFlags(item->flags() | Qt::ItemIsUserCheckable);
            item->setCheckState(Qt::Checked);
            item->setData(Qt::UserRole, i);

            QString tip = tr("Mode: %1\nPrompt: %2\nExecutable () blocks: %3\nSize: %4 KB\nStatus: %5")
                .arg(m)
                .arg(promptStr.isEmpty() ? tr("(no prompt)") : promptStr)
                .arg(nExec)
                .arg(QString::number(kb, 'f', 1))
                .arg(verified ? tr("Validation Server verified") : tr("Will verify on shutdown"));
            item->setToolTip(tip);
        }
        dlgLayout->addWidget(blockList, 1);

        QLabel* summaryLbl = new QLabel(&ragDlg);
        summaryLbl->setWordWrap(true);
        dlgLayout->addWidget(summaryLbl);

        QHBoxLayout* btnRow = new QHBoxLayout;
        btnRow->addStretch();
        QPushButton* skipBtn = new QPushButton(tr("Skip"), &ragDlg);
        QPushButton* feedBtn = new QPushButton(tr("Feed Selected (%1)").arg(arr.size()), &ragDlg);
        feedBtn->setDefault(true);
        btnRow->addWidget(skipBtn);
        btnRow->addWidget(feedBtn);
        dlgLayout->addLayout(btnRow);

        auto updateSummary = [&]() {
            int selCount = 0;
            int cntAppend = 0, execAppend = 0;
            int cntGenerate = 0, execGenerate = 0;
            int cntCompose = 0, execCompose = 0;
            int cntDesign = 0, execDesign = 0;
            int totalChunks = 0;
            int totalChars = 0;
            int unverifiedCount = 0;

            for (int i = 0; i < blockList->count(); ++i) {
                QListWidgetItem* it = blockList->item(i);
                if (!it || it->checkState() != Qt::Checked)
                    continue;
                ++selCount;
                QJsonObject obj = arr[i].toObject();
                QString m = obj["detected_mode"].toString("append");
                int nExec = obj["num_exec_blocks"].toInt(1);
                totalChunks += obj["num_chunks"].toInt(1);
                totalChars += obj["char_count"].toInt(0);
                if (!obj["val_server_verified"].toBool(false))
                    ++unverifiedCount;

                if (m == "generate") { ++cntGenerate; execGenerate += nExec; }
                else if (m == "compose") { ++cntCompose; execCompose += nExec; }
                else if (m == "design") { ++cntDesign; execDesign += nExec; }
                else { ++cntAppend; execAppend += nExec; }
            }

            int totalExec = execAppend + execGenerate + execCompose + execDesign;
            double estSeconds = 0.0;
            if (selCount > 0) {
                estSeconds = (canUseWarmDaemon ? 0.8 : 4.5) + (totalChunks * 0.12) + (totalExec * 0.02);
                if (!hasVectorDb)
                    estSeconds += 15.0;
                if (unverifiedCount > 0)
                    estSeconds += 1.8 + (unverifiedCount * 0.15);
            }
            double sizeKb = totalChars / 1024.0;

            QStringList breakdownLines;
            if (cntAppend > 0)   breakdownLines << tr("• Append: %1 block(s) (%2 executable () blocks)").arg(cntAppend).arg(execAppend);
            if (cntGenerate > 0) breakdownLines << tr("• Generate: %1 block(s) (%2 executable () blocks)").arg(cntGenerate).arg(execGenerate);
            if (cntCompose > 0)  breakdownLines << tr("• Compose: %1 block(s) (%2 executable () blocks)").arg(cntCompose).arg(execCompose);
            if (cntDesign > 0)   breakdownLines << tr("• Design: %1 block(s) (%2 executable () blocks)").arg(cntDesign).arg(execDesign);

            if (selCount == 0) {
                summaryLbl->setText(tr("No blocks selected (0 of %1). Click \"Skip\" to close without feeding RAGs.").arg(arr.size()));
            } else {
                summaryLbl->setText(tr(
                    "Selected: %1 of %2 block(s)\n%3\n"
                    "Total: %4 executable () block(s) across %5 vector chunk(s) (%6 KB)\n"
                    "Estimated Cost: $0.00 (100% programmatic & local embeddings, 0 LLM calls)  |  Estimated Time: ~%7 s"
                ).arg(selCount)
                 .arg(arr.size())
                 .arg(breakdownLines.join("\n"))
                 .arg(totalExec)
                 .arg(totalChunks)
                 .arg(QString::number(sizeKb, 'f', 1))
                 .arg(QString::number(estSeconds, 'f', 1)));
            }
            feedBtn->setText(tr("Feed Selected (%1)").arg(selCount));
            feedBtn->setEnabled(selCount > 0);
        };

        QObject::connect(blockList, &QListWidget::itemChanged, &ragDlg, [&](QListWidgetItem*) {
            updateSummary();
        });
        QObject::connect(selectAllBtn, &QPushButton::clicked, &ragDlg, [&]() {
            blockList->blockSignals(true);
            for (int i = 0; i < blockList->count(); ++i)
                blockList->item(i)->setCheckState(Qt::Checked);
            blockList->blockSignals(false);
            updateSummary();
        });
        QObject::connect(deselectAllBtn, &QPushButton::clicked, &ragDlg, [&]() {
            blockList->blockSignals(true);
            for (int i = 0; i < blockList->count(); ++i)
                blockList->item(i)->setCheckState(Qt::Unchecked);
            blockList->blockSignals(false);
            updateSummary();
        });
        QObject::connect(skipBtn, &QPushButton::clicked, &ragDlg, &QDialog::reject);
        QObject::connect(feedBtn, &QPushButton::clicked, &ragDlg, &QDialog::accept);

        updateSummary();

        if (ragDlg.exec() == QDialog::Accepted) {
            hasExplicitRagSelection = true;
            for (int i = 0; i < blockList->count(); ++i) {
                QListWidgetItem* it = blockList->item(i);
                if (!it || it->checkState() != Qt::Checked)
                    continue;
                if (i < pendingFileCount) {
                    selectedRagIndices.append(i);
                    QString h = arr[i].toObject()["content_hash"].toString();
                    if (!h.isEmpty())
                        selectedRagHashes.append(h);
                } else {
                    int extraIdx = i - pendingFileCount;
                    if (extraIdx >= 0 && extraIdx < extraRagCandidates.size()) {
                        filteredExtraRagCandidates.append(extraRagCandidates[extraIdx]);
                    }
                }
            }
            processRagBlocks = (!selectedRagIndices.isEmpty() || !filteredExtraRagCandidates.isEmpty());
        } else {
            processRagBlocks = false;
        }
    }

    QString pendingDirtyRagPath = scriptDir + "/use-logs/.pending_dirty_rag_blocks.json";
    bool processDirtyRagBlocks = false;
    QJsonArray selectedDirtyRagFingerprints;
    QJsonArray dirtyArr;
    if (QFile::exists(pendingDirtyRagPath)) {
        QFile dirtyFile(pendingDirtyRagPath);
        if (dirtyFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            QJsonDocument dirtyDoc = QJsonDocument::fromJson(dirtyFile.readAll());
            dirtyFile.close();
            if (dirtyDoc.isArray()) {
                dirtyArr = dirtyDoc.array();
            }
        }
    }

    if (!dirtyArr.isEmpty()) {
        QDialog dirtyDlg;
        dirtyDlg.setWindowTitle(tr("Label Dirty RAG Blocks"));
        dirtyDlg.resize(640, 420);

        QVBoxLayout* dirtyLay = new QVBoxLayout(&dirtyDlg);
        QLabel* dirtyHeader = new QLabel(
            tr("The following failsafe KB block(s) failed Validation Server checks during this performance.\n"
               "Select which blocks to label in the separate Dirty RAG (dirty_rag/dirty-failsafe-<mode>.scd):"),
            &dirtyDlg
        );
        dirtyHeader->setWordWrap(true);
        dirtyLay->addWidget(dirtyHeader);

        QHBoxLayout* dirtySelRow = new QHBoxLayout;
        QPushButton* dirtySelAllBtn = new QPushButton(tr("Select All"), &dirtyDlg);
        QPushButton* dirtyDeselAllBtn = new QPushButton(tr("Deselect All"), &dirtyDlg);
        dirtySelRow->addWidget(dirtySelAllBtn);
        dirtySelRow->addWidget(dirtyDeselAllBtn);
        dirtySelRow->addStretch();
        dirtyLay->addLayout(dirtySelRow);

        QListWidget* dirtyList = new QListWidget(&dirtyDlg);
        dirtyList->setAlternatingRowColors(true);
        dirtyList->setSelectionMode(QAbstractItemView::NoSelection);
        dirtyList->setMinimumHeight(160);

        for (int i = 0; i < dirtyArr.size(); ++i) {
            QJsonObject obj = dirtyArr[i].toObject();
            QString m = obj["mode"].toString("append").toUpper();
            QString preview = obj["header_preview"].toString().simplified();
            if (preview.isEmpty()) preview = tr("KB block #%1").arg(i + 1);
            if (preview.length() > 54) preview = preview.left(51) + "...";
            QString errLine = obj["error"].toString().section('\n', 0, 0).simplified();
            if (errLine.length() > 64) errLine = errLine.left(61) + "...";
            QString fp = obj["fingerprint"].toString();

            QString itemLabel = tr("[%1] %2  —  %3").arg(m, preview, errLine);
            QListWidgetItem* item = new QListWidgetItem(itemLabel, dirtyList);
            item->setFlags(item->flags() | Qt::ItemIsUserCheckable);
            item->setCheckState(Qt::Checked);
            item->setData(Qt::UserRole, fp);
            item->setToolTip(
                tr("Mode: %1\nSource: %2\nFingerprint: %3\nError: %4")
                    .arg(m, obj["source_file"].toString(), fp, obj["error"].toString()));
        }
        dirtyLay->addWidget(dirtyList, 1);

        QLabel* dirtySummaryLbl = new QLabel(&dirtyDlg);
        dirtySummaryLbl->setWordWrap(true);
        dirtyLay->addWidget(dirtySummaryLbl);

        QHBoxLayout* dirtyBtnRow = new QHBoxLayout;
        dirtyBtnRow->addStretch();
        QPushButton* dirtySkipBtn = new QPushButton(tr("Skip"), &dirtyDlg);
        QPushButton* dirtyLabelBtn = new QPushButton(tr("Label Selected (%1)").arg(dirtyArr.size()), &dirtyDlg);
        dirtyLabelBtn->setDefault(true);
        dirtyBtnRow->addWidget(dirtySkipBtn);
        dirtyBtnRow->addWidget(dirtyLabelBtn);
        dirtyLay->addLayout(dirtyBtnRow);

        auto updateDirtySummary = [&]() {
            int selCount = 0;
            for (int i = 0; i < dirtyList->count(); ++i) {
                QListWidgetItem* it = dirtyList->item(i);
                if (it && it->checkState() == Qt::Checked)
                    ++selCount;
            }
            if (selCount == 0) {
                dirtySummaryLbl->setText(
                    tr("No blocks selected (0 of %1). Click \"Skip\" to leave the Dirty RAG untouched.").arg(dirtyArr.size()));
            } else {
                dirtySummaryLbl->setText(
                    tr("Selected %1 of %2 failed block(s) to record in dirty_rag/dirty-failsafe-<mode>.scd.\n"
                       "Labeled blocks are kept out of ChromaDB and skipped automatically in future instant triggers.")
                        .arg(selCount).arg(dirtyArr.size()));
            }
            dirtyLabelBtn->setText(tr("Label Selected (%1)").arg(selCount));
            dirtyLabelBtn->setEnabled(selCount > 0);
        };

        QObject::connect(dirtyList, &QListWidget::itemChanged, &dirtyDlg, [&](QListWidgetItem*) {
            updateDirtySummary();
        });
        QObject::connect(dirtySelAllBtn, &QPushButton::clicked, &dirtyDlg, [&]() {
            dirtyList->blockSignals(true);
            for (int i = 0; i < dirtyList->count(); ++i)
                dirtyList->item(i)->setCheckState(Qt::Checked);
            dirtyList->blockSignals(false);
            updateDirtySummary();
        });
        QObject::connect(dirtyDeselAllBtn, &QPushButton::clicked, &dirtyDlg, [&]() {
            dirtyList->blockSignals(true);
            for (int i = 0; i < dirtyList->count(); ++i)
                dirtyList->item(i)->setCheckState(Qt::Unchecked);
            dirtyList->blockSignals(false);
            updateDirtySummary();
        });
        QObject::connect(dirtySkipBtn, &QPushButton::clicked, &dirtyDlg, &QDialog::reject);
        QObject::connect(dirtyLabelBtn, &QPushButton::clicked, &dirtyDlg, &QDialog::accept);

        updateDirtySummary();

        if (dirtyDlg.exec() == QDialog::Accepted) {
            for (int i = 0; i < dirtyList->count(); ++i) {
                QListWidgetItem* it = dirtyList->item(i);
                if (!it || it->checkState() != Qt::Checked)
                    continue;
                QString fp = it->data(Qt::UserRole).toString();
                if (!fp.isEmpty())
                    selectedDirtyRagFingerprints.append(fp);
            }
            processDirtyRagBlocks = !selectedDirtyRagFingerprints.isEmpty();
        } else {
            processDirtyRagBlocks = false;
        }
    }

    QJsonObject data;
    data["process_fixes"] = processFixes;
    data["process_rag_blocks"] = processRagBlocks;
    data["process_dirty_rag_blocks"] = processDirtyRagBlocks;
    if (processDirtyRagBlocks) {
        data["selected_dirty_rag_fingerprints"] = selectedDirtyRagFingerprints;
    }
    // Skip blocking Google Docs network sync on shutdown; connectDocumentSignals() syncs
    // completed session logs asynchronously in the background on next IDE startup.
    data["sync_to_docs"] = false;
    if (processRagBlocks && hasExplicitRagSelection) {
        data["selected_rag_hashes"] = selectedRagHashes;
        data["selected_rag_indices"] = selectedRagIndices;
        if (!filteredExtraRagCandidates.isEmpty()) {
            data["extra_rag_candidates"] = filteredExtraRagCandidates;
        }
    } else if (processRagBlocks && !extraRagCandidates.isEmpty()) {
        data["extra_rag_candidates"] = extraRagCandidates;
    }
    if (!activeFilePath.isEmpty()) {
        data["active_file"] = activeFilePath;
    }

    QString progressText = (processFixes && (processRagBlocks || processDirtyRagBlocks))
        ? tr("Processing learnings & RAG updates...")
        : (processFixes ? tr("Processing session learnings...")
                        : (processRagBlocks ? tr("Feeding failsafe RAGs...")
                                            : (processDirtyRagBlocks ? tr("Labeling dirty RAG blocks...")
                                                                     : tr("Saving session logs..."))));
    QString titleText = (processFixes || processRagBlocks || processDirtyRagBlocks)
        ? tr("Closing — Processing")
        : tr("Closing — Saving");

    QProgressDialog progress(progressText, QString(), 0, 0, nullptr);
    progress.setWindowTitle(titleText);
    progress.setWindowModality(Qt::ApplicationModal);
    progress.setCancelButton(nullptr);
    progress.setMinimumDuration(0);
    progress.show();
    QApplication::processEvents();

    bool completedViaDaemon = false;
    if (mDaemonProcess && mDaemonProcess->state() == QProcess::Running && mDaemonReady && !mDaemonBusy) {
        // Fast path (~1-3s): execute save_session_log inside the already-warmed persistent daemon
        // (HuggingFace BGE embeddings & torch already in RAM — avoids 25-35s cold subprocess import)
        bool daemonDone = false;
        runBackendCommand("save_session_log", data, [&daemonDone](const QJsonObject&) {
            daemonDone = true;
        });
        const int maxWaitMs = (processFixes && processRagBlocks) ? 40000 : ((processFixes || processRagBlocks) ? 25000 : 4000);
        int waitedMs = 0;
        while (!daemonDone && mDaemonProcess && mDaemonProcess->state() == QProcess::Running && waitedMs < maxWaitMs) {
            QApplication::processEvents();
            QThread::msleep(50);
            waitedMs += 50;
        }
        completedViaDaemon = daemonDone;
    }

    if (!completedViaDaemon) {
        // Fallback path if the daemon was not running or busy
        QJsonDocument doc(data);
        QString tempPath = QDir::tempPath() + "/sc_gen_shutdown_" + QUuid::createUuid().toString(QUuid::WithoutBraces) + ".json";
        QFile tempFile(tempPath);
        if (tempFile.open(QIODevice::WriteOnly)) {
            tempFile.write(doc.toJson(QJsonDocument::Compact));
            tempFile.close();
        }

        QStringList args;
        args << backendScriptPath() << "save_session_log" << tempPath;

        QProcess proc;
        proc.setWorkingDirectory(scriptDir);
        proc.start(pythonPath(), args);
        const int maxFallbackMs = (processFixes && processRagBlocks) ? 90000 : ((processFixes || processRagBlocks) ? 45000 : 8000);
        int elapsed = 0;
        while (!proc.waitForFinished(200)) {
            QApplication::processEvents();
            elapsed += 200;
            if (elapsed >= maxFallbackMs) {
                proc.kill();
                break;
            }
        }
        QFile::remove(tempPath);
    }

    progress.close();
}

void AiAssistWidget::onKbSourceEditClicked() {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    QString kbDir = scriptDir.filePath("knowledge_base");
    
    QDir dir(kbDir);
    QStringList scdFiles = dir.entryList(QStringList() << "*.scd" << "*.md" << "*.txt", QDir::Files);
    
    if (scdFiles.isEmpty()) {
        QMessageBox::information(this, tr("Knowledge Base"), tr("No source files found in knowledge_base folder."));
        return;
    }
    
    QDialog dlg(this);
    dlg.setWindowTitle(tr("Knowledge Base Source Editor"));
    dlg.resize(800, 500);
    
    QHBoxLayout* mainLay = new QHBoxLayout(&dlg);
    
    // File list on the left
    QListWidget* fileList = new QListWidget;
    fileList->setFixedWidth(200);
    for (const QString& file : scdFiles) {
        fileList->addItem(file);
    }
    mainLay->addWidget(fileList);
    
    // Editor on the right
    QVBoxLayout* rightLay = new QVBoxLayout;
    QPlainTextEdit* editor = new QPlainTextEdit;
    editor->setPlaceholderText(tr("Select a file from the list to edit it."));
    rightLay->addWidget(editor);
    
    // Save button
    QPushButton* saveBtn = new QPushButton(tr("Save"));
    rightLay->addWidget(saveBtn);
    mainLay->addLayout(rightLay);
    
    QString currentFilePath;
    
    // Connect file selection
    QObject::connect(fileList, &QListWidget::currentTextChanged, [&](const QString& fileName) {
        currentFilePath = dir.filePath(fileName);
        QFile f(currentFilePath);
        if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
            editor->setPlainText(QString::fromUtf8(f.readAll()));
        }
    });
    
    // Connect save
    QObject::connect(saveBtn, &QPushButton::clicked, [&]() {
        if (currentFilePath.isEmpty()) return;
        QFile f(currentFilePath);
        if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
            f.write(editor->toPlainText().toUtf8());
            QMessageBox::information(&dlg, tr("Saved"), tr("File saved successfully."));
        }
    });
    
    // Select first file
    if (fileList->count() > 0)
        fileList->setCurrentRow(0);
    
    dlg.exec();
}

// --- System Message Slot Implementations ---

QString AiAssistWidget::systemMessagesDir() const {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    return scriptDir.filePath("system_messages");
}

void AiAssistWidget::onGenPlanSysClicked() { openSysMessageEditor(mGenPlanSysMsgs); }
void AiAssistWidget::onGenCodeSysClicked() { openSysMessageEditor(mGenCodeSysMsgs); }
void AiAssistWidget::onDesignPlanSysClicked() { openSysMessageEditor(mDesignPlanSysMsgs); }
void AiAssistWidget::onDesignCodeSysClicked() { openSysMessageEditor(mDesignCodeSysMsgs); }
void AiAssistWidget::onComposePlanSysClicked() { openSysMessageEditor(mComposePlanSysMsgs); }
void AiAssistWidget::onComposeCodeSysClicked() { openSysMessageEditor(mComposeCodeSysMsgs); }
void AiAssistWidget::onAppSysClicked() { openSysMessageEditor(mAppendSysMsgs); }
void AiAssistWidget::onFixSysClicked() { openSysMessageEditor(mFixSysMsgs); }
void AiAssistWidget::onRemSysClicked() { openSysMessageEditor(mRemakeSysMsgs); }
void AiAssistWidget::onLearnSysClicked() { openSysMessageEditor(mLearnSysMsgs); }

void AiAssistWidget::saveSysMsgDefaults() {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    QString filePath = scriptDir.filePath("sys_msgs_defaults.json");

    QJsonObject obj;
    obj["gen_plan"] = QJsonArray::fromStringList(mGenPlanSysMsgs);
    obj["gen_code"] = QJsonArray::fromStringList(mGenCodeSysMsgs);
    obj["design_plan"] = QJsonArray::fromStringList(mDesignPlanSysMsgs);
    obj["design_code"] = QJsonArray::fromStringList(mDesignCodeSysMsgs);
    obj["compose_plan"] = QJsonArray::fromStringList(mComposePlanSysMsgs);
    obj["compose_code"] = QJsonArray::fromStringList(mComposeCodeSysMsgs);
    obj["append"] = QJsonArray::fromStringList(mAppendSysMsgs);
    obj["fix"] = QJsonArray::fromStringList(mFixSysMsgs);
    obj["remake"] = QJsonArray::fromStringList(mRemakeSysMsgs);
    obj["learn"] = QJsonArray::fromStringList(mLearnSysMsgs);
    obj["custom"] = QJsonArray::fromStringList(mCustomSelectedSysMsgs);

    QFile f(filePath);
    if (f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    }
}

void AiAssistWidget::loadSysMsgDefaults() {
    QString backendScript = backendScriptPath();
    QDir scriptDir(QFileInfo(backendScript).absolutePath());
    QString filePath = scriptDir.filePath("sys_msgs_defaults.json");

    QFile f(filePath);
    if (!f.exists() || !f.open(QIODevice::ReadOnly | QIODevice::Text))
        return;

    QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) return;
    QJsonObject obj = doc.object();

    auto load = [&](const QString& key, QStringList& target) {
        if (obj.contains(key)) {
            QJsonArray arr = obj[key].toArray();
            target.clear();
            for (int i = 0; i < arr.size(); ++i)
                target.append(arr[i].toString());
        }
    };
    load("gen_plan", mGenPlanSysMsgs);
    load("gen_code", mGenCodeSysMsgs);
    load("design_plan", mDesignPlanSysMsgs);
    load("design_code", mDesignCodeSysMsgs);
    load("compose_plan", mComposePlanSysMsgs);
    load("compose_code", mComposeCodeSysMsgs);
    load("append", mAppendSysMsgs);
    load("fix", mFixSysMsgs);
    load("remake", mRemakeSysMsgs);
    load("learn", mLearnSysMsgs);
    load("custom", mCustomSelectedSysMsgs);
}



void AiAssistWidget::onErrorCheckTimeout() {
    mWaitingForErrorCheck = false;
    bool wasXErrorInFlight = mXErrorCheckInFlight;
    mXErrorCheckInFlight = false;
    mXLastInsertedChunk.clear();
    mXLastNavEntryId = 0;
    mXLastNavDoc = nullptr;
    mRagFallbackCode.clear();
    mPendingFallbackMode.clear();

    if (wasXErrorInFlight && !mXCurrentCandidateCode.trimmed().isEmpty()) {
        mRagVerifyQueue.enqueue({ mXCurrentCandidateCode, mXCurrentPrompt, mXCurrentMode, true });
        mXCurrentCandidateCode.clear();
    } else if (!mPendingAppendRagCode.trimmed().isEmpty()) {
        mRagVerifyQueue.enqueue({ mPendingAppendRagCode, mPendingAppendRagPrompt, QStringLiteral("append"), false });
        mPendingAppendRagCode.clear();
        mPendingAppendRagPrompt.clear();
    }

    // Drain any queued user-facing Append / X-Append jobs FIRST; background RAG verification
    // only starts once the user queues are empty.
    processAppendQueue();
    processXAppendQueue();
    processRagVerifyQueue();
    updateCancelButtonState();
}

void AiAssistWidget::applyRagFallback() {
    mXErrorCheckInFlight = false;
    mXCurrentCandidateCode.clear();
    mPendingAppendRagCode.clear();
    mPendingAppendRagPrompt.clear();
    qDebug() << "[AutoAppend] applyRagFallback triggered! mode:" << mPendingFallbackMode;
    QString mode = mPendingFallbackMode.isEmpty() ? QStringLiteral("append") : mPendingFallbackMode;
    QString fbLabel = (mode == "design") ? tr("Randomized Subtractive Synth") : tr("RAG Block");

    mAutoAppendLog->append("<span style='color:#e74c3c;'>[RAG FAILSAFE]</span> LLM code errored! Clearing layers and applying fallback...");
    if (mXAutoAppendLog) {
        if (mXCurrentFixAttempt > 0 && mXCurrentMaxFixAttempts > 0) {
            mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[AUTO-FIX \xE2\x9C\x96]</span> Exhausted %1/%2 Auto-Fix attempt(s) \xE2\x86\x92 triggering %3 failsafe...")
                .arg(mXCurrentFixAttempt).arg(mXCurrentMaxFixAttempts).arg(fbLabel));
        }
        mXAutoAppendLog->append(QString("<span style='color:#e74c3c;'>[FAILSAFE - %1]</span> Main server runtime error detected! Clearing layers and applying %2...")
            .arg(mode.toUpper()).arg(fbLabel));
    }

    QString code = mRagFallbackCode;
    runRagFailsafeCode(code, mode, [this, mode]() {
        mRagFallbackCode.clear();
        mPendingFallbackMode.clear();
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(QString("<span style='color:#2ecc71;'>[FAILSAFE OK - %1]</span> Fallback block evaluated and composition state reset")
                .arg(mode.toUpper()));
        }
        processAppendQueue(); // Continue processing any pending dictates
        processXAppendQueue();
        updateCancelButtonState();
    });
}

void AiAssistWidget::runRagFailsafeCode(const QString& code, const QString& mode, std::function<void()> onDone,
                                        const QString& prompt) {
    if (code.trimmed().isEmpty()) {
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append(QString("<span style='color:#f39c12;'>[FAILSAFE SKIPPED - %1]</span> Empty fallback block; preserving current live audio.")
                .arg(mode.toUpper()));
        }
        mXFallbackInFlight = false;
        updateCancelButtonState();
        if (onDone) onDone();
        return;
    }
    mXFallbackInFlight = true;
    updateCancelButtonState();
    QString effectivePrompt = prompt.trimmed();
    if (effectivePrompt.isEmpty())
        effectivePrompt = mXCurrentPrompt.trimmed();
    if (effectivePrompt.isEmpty())
        effectivePrompt = mPendingAppendRagPrompt.trimmed();
    // 1. Selective reset that preserves active Design synthesizers (windows, MIDIdefs,
    //    synth/fx/master groups, voices, buses) AND any ongoing Design sequencing
    //    (ScStepSeq routine/clock, Pbindef(\subtractiveDesignSeq), or design-named Pdef/Tdef).
    // LIVE-SAFE: when a composition is already sounding, the failsafe is ADDITIVE. Wiping every
    // Tdef/Pdef/Ndef on a single failed prompt would silence the whole performance.
    const QString compTrim = mCompositionState.trimmed();
    const bool additiveFailsafe = !compTrim.isEmpty() && compTrim != QStringLiteral("(Empty)");
    if (mode != QStringLiteral("design")) {
        stopComposeFailsafeCountdown(false);
    }
    bool ranResetScript = false;
    if (mode != QStringLiteral("design") && !additiveFailsafe) {
        QString resetScript = QStringLiteral(
            "(\n"
            "try {\n"
            "    Tdef.all.keysValuesDo { |k, t|\n"
            "        var ks = k.asString.toLower;\n"
            "        if(ks.contains(\"design\").not and: { ks.contains(\"stepseq\").not }) {\n"
            "            try { t.stop } {};\n"
            "            try { t.clear } {};\n"
            "        };\n"
            "    };\n"
            "} {};\n"
            "try {\n"
            "    Pdef.all.keysValuesDo { |k, p|\n"
            "        var ks = k.asString.toLower;\n"
            "        if(k != \\subtractiveDesignSeq and: { ks.contains(\"design\").not } and: { ks.contains(\"stepseq\").not }) {\n"
            "            try { p.stop } {};\n"
            "            try { p.clear } {};\n"
            "        };\n"
            "    };\n"
            "} {};\n"
            "try {\n"
            "    Ndef.dictFor(Server.default).envir.keysValuesDo { |k, proxy|\n"
            "        var ks = k.asString.toLower;\n"
            "        if(k != \\subtractiveDesign and: { ks.contains(\"design\").not }) {\n"
            "            try { proxy.clear(1) } {};\n"
            "        };\n"
            "    };\n"
            "} {};\n"
            ")"
        );
        Main::evaluateCode(resetScript);
        ranResetScript = true;
    }

    // 2. Wait 300ms ONLY when a reset script ran; otherwise insert + evaluate immediately (0ms delay).
    const int settleDelayMs = ranResetScript ? 300 : 0;
    QTimer::singleShot(settleDelayMs, this, [this, code, mode, effectivePrompt, onDone]() {
        // 3. Insert into active document
        Document* doc = Main::instance()->documentManager()->activeDocument();
        int fallbackNavIdx = 1;
        if (doc) {
            const int navIdx = promptNavBar() ? promptNavBar()->nextInteractionIndex(doc) : 1;
            fallbackNavIdx = navIdx;
            const QString failsafeModel = QStringLiteral("failsafe");
            const QString headerLine = PromptNavBar::formatHeaderComment(mode, navIdx, effectivePrompt, failsafeModel);
            QTextCursor cursor(doc->textDocument());
            QString docText = doc->textDocument()->toPlainText();
            int codeStartPos = 0;
            QString insertedBlock = headerLine + "\n// [FAILSAFE APPLIED]\n" + code.trimmed();

            // If another LLM block is currently streaming or awaiting validation in this document,
            // insert the Instant RAG block cleanly BEFORE that in-flight block and shift its
            // tracked character offsets so neither block interferes with or overwrites the other.
            int activeBlockStart = -1;
            if (mStreamTarget == StreamTarget::Code && mStreamHasInserted && mStreamDoc == doc && mStreamOuterStartPos >= 0) {
                activeBlockStart = mStreamOuterStartPos;
            } else if (mXStreamDoc == doc && mXStreamOuterStart >= 0 && mXStreamOuterLen > 0) {
                activeBlockStart = mXStreamOuterStart;
            }

            if (activeBlockStart >= 0 && activeBlockStart <= docText.length()) {
                QString prefix;
                if (activeBlockStart > 0 && !docText.left(activeBlockStart).endsWith(QStringLiteral("\n\n"))) {
                    prefix = docText.left(activeBlockStart).endsWith(QLatin1Char('\n'))
                        ? QStringLiteral("\n")
                        : QStringLiteral("\n\n");
                }
                const QString chunk = prefix + insertedBlock + QStringLiteral("\n\n");
                cursor.setPosition(activeBlockStart);
                codeStartPos = activeBlockStart + prefix.length();
                cursor.insertText(chunk);
                shiftActiveStreamOffsets(doc, activeBlockStart, chunk.length());
            } else {
                int historyIdx = docText.lastIndexOf("//History.end;");
                if (historyIdx != -1) {
                    cursor.setPosition(historyIdx);
                    codeStartPos = historyIdx;
                    cursor.insertText(insertedBlock + "\n\n");
                } else {
                    cursor.movePosition(QTextCursor::End);
                    codeStartPos = cursor.position() + 2;
                    cursor.insertText("\n\n" + insertedBlock);
                }
            }
            registerPromptNavBlock(doc, mode, effectivePrompt, codeStartPos, insertedBlock, failsafeModel);
        }
        
        // 4. Auto-execute the fallback block
        if (mode == QStringLiteral("design") && mXDesignMidiCombo) {
            applySelectedDesignMidiToLang(mXDesignMidiCombo->currentData().toString());
        }
        evaluateCodeBlocks(code);
        emit xAppendEvaluated(mode, fallbackNavIdx, code);
        if (mode == QStringLiteral("compose")) {
            startComposeFailsafeCountdown(code);
        }
        
        // 5. Synchronously update daemon + C++ composition state BEFORE releasing the fallback
        //    gate and draining the next queued prompt, so any subsequent APPEND block (including
        //    "finalize a peca") receives the exact instruments/state introduced by this Fast RAG block.
        QJsonObject cmd;
        cmd["code"] = code;
        cmd["mode"] = mode;
        cmd["preserve_design"] = true;
        cmd["preserve_non_design"] = true;
        cmd["reset_design_tracker"] = false;
        cmd["composition_state"] = mCompositionState;
        if (doc) {
            cmd["active_file"] = doc->filePath();
        }

        auto finishFallback = [this, onDone]() {
            mXFallbackInFlight = false;
            updateCancelButtonState();
            if (onDone) onDone();
            processXInstantRagQueue();
            processXAppendQueue();
        };

        if (mDaemonProcess && mDaemonReady) {
            runPriorityBackendCommand("reset_composition_state", cmd, [this, finishFallback](const QJsonObject& res) {
                QString newState = res["composition_state"].toString();
                if (newState.isEmpty())
                    newState = res["new_composition_state"].toString();
                if (!newState.isEmpty()) {
                    mCompositionState = newState;
                }
                finishFallback();
            });
        } else {
            finishFallback();
        }
    });
}

// --- Parallel Validation Server (sclang + muted parallel Server on Port 57111) ---

void AiAssistWidget::startValidationServer() {
    if (mValidationProcess) return;

    mValidationProcess = new QProcess(this);
    mValidationOutputBuffer.clear();
    mValidationReady = false;
    mValidationBusy = false;

    if (!mValidationTimeoutTimer) {
        mValidationTimeoutTimer = new QTimer(this);
        mValidationTimeoutTimer->setSingleShot(true);
        connect(mValidationTimeoutTimer, &QTimer::timeout, this, [this]() {
            if (!mValidationBusy) return;
            mValidationBusy = false;
            qWarning() << "[ValServer] Validation timed out; checking buffer for errors...";
            bool hasErr = mValidationOutputBuffer.contains("ERROR:", Qt::CaseInsensitive)
                       || mValidationOutputBuffer.contains("__VAL_ERROR__", Qt::CaseSensitive)
                       || mValidationOutputBuffer.contains("syntax error", Qt::CaseInsensitive);
            if (mValServerStatusLabel) {
                mValServerStatusLabel->setText(hasErr ? tr("✖ Failed (Timeout)") : tr("✔ Ready (57111)"));
                mValServerStatusLabel->setStyleSheet(hasErr
                    ? "QLabel { background-color: #641e16; color: #f1948a; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }"
                    : "QLabel { background-color: #145a32; color: #2ecc71; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
            }
            if (mValidationCallback) {
                auto cb = std::move(mValidationCallback);
                mValidationCallback = nullptr;
                cb(!hasErr, hasErr ? mValidationOutputBuffer : QString());
            }
            updateCancelButtonState();
            processValidationQueue();
            processXInstantRagQueue();
            processXAppendQueue();
            processRagVerifyQueue();
        });
    }

    Settings::Manager* settings = Main::settings();
    settings->beginGroup("IDE/interpreter");
    QString workingDirectory = settings->value("runtimeDir").toString();
    QString configFile = settings->value("configFile").toString();
    settings->endGroup();

    QString sclangCommand;
#ifdef Q_OS_MAC
    sclangCommand = standardDirectory(ScResourceDir) + "/../MacOS/sclang";
#else
    QString appDirSclang = QDir(QApplication::applicationDirPath()).filePath("sclang.exe");
    if (QFileInfo::exists(appDirSclang))
        sclangCommand = appDirSclang;
    else
        sclangCommand = "sclang";
#endif

    QStringList sclangArguments;
    if (!configFile.isEmpty())
        sclangArguments << "-l" << configFile;
    // Use -i scval so Platform.ideName == "scval" (skips startup.scd and hardware audio/MIDI/window side-effects)
    // and a separate UDP port (57129) so it never collides with main sclang (57120)
    sclangArguments << "-i" << "scval" << "-u" << "57129";

    if (!workingDirectory.isEmpty())
        mValidationProcess->setWorkingDirectory(workingDirectory);

    connect(mValidationProcess, &QProcess::readyReadStandardOutput, this, [this]() {
        if (!mValidationProcess) return;
        QString out = QString::fromUtf8(mValidationProcess->readAllStandardOutput());
        handleValidationServerOutput(out);
    });

    connect(mValidationProcess, &QProcess::readyReadStandardError, this, [this]() {
        if (!mValidationProcess) return;
        QString err = QString::fromUtf8(mValidationProcess->readAllStandardError());
        handleValidationServerOutput("ERROR: " + err);
    });

    connect(mValidationProcess, QOverload<int, QProcess::ExitStatus>::of(&QProcess::finished),
            this, [this](int exitCode, QProcess::ExitStatus) {
        mValidationReady = false;
        mValidationBusy = false;
        if (mValServerStatusLabel) {
            mValServerStatusLabel->setText(tr("Stopped (%1)").arg(exitCode));
            mValServerStatusLabel->setStyleSheet(
                "QLabel { background-color: #641e16; color: #f1948a; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        }
        if (mValidationCallback) {
            auto cb = std::move(mValidationCallback);
            mValidationCallback = nullptr;
            cb(false, tr("Validation sclang process exited unexpectedly (code %1)").arg(exitCode));
        }
        updateCancelButtonState();
        processValidationQueue();
        processXInstantRagQueue();
        processXAppendQueue();
        processRagVerifyQueue();
    });

    if (mValServerStatusLabel) {
        mValServerStatusLabel->setText(tr("● Booting (57111)..."));
        mValServerStatusLabel->setStyleSheet(
            "QLabel { background-color: #2c3e50; color: #f39c12; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    }

    mValidationProcess->start(sclangCommand, sclangArguments, QIODevice::ReadWrite | QIODevice::Text);
}

void AiAssistWidget::stopValidationServer() {
    if (mValidationTimeoutTimer)
        mValidationTimeoutTimer->stop();
    mValidationCallback = nullptr;
    mValidationQueue.clear();
    mValidationBusy = false;
    mValidationReady = false;

    if (mValidationProcess) {
        disconnect(mValidationProcess, nullptr, this, nullptr);
        if (mValidationProcess->state() == QProcess::Running) {
            QByteArray exitCmd = "if(s.notNil) { s.quit }; 0.exit\n\x0c";
            mValidationProcess->write(exitCmd);
            mValidationProcess->closeWriteChannel();
            if (!mValidationProcess->waitForFinished(1000)) {
                mValidationProcess->kill();
                mValidationProcess->waitForFinished(300);
            }
        }
        delete mValidationProcess;
        mValidationProcess = nullptr;
    }
}

void AiAssistWidget::handleValidationServerOutput(const QString& chunk) {
    if (chunk.isEmpty()) return;

    if (mValServerConsole) {
        mValServerConsole->moveCursor(QTextCursor::End);
        mValServerConsole->insertPlainText(chunk);
        QScrollBar* sb = mValServerConsole->verticalScrollBar();
        if (sb) sb->setValue(sb->maximum());
    }

    mValidationOutputBuffer += chunk;
    if (mValidationOutputBuffer.length() > 32000) {
        mValidationOutputBuffer = mValidationOutputBuffer.right(16000);
    }

    // 1. Detect initial class library compile completion -> configure parallel server on port 57111
    if (!mValidationReady && (mValidationOutputBuffer.contains("Welcome to SuperCollider")
                              || mValidationOutputBuffer.contains("compile done"))) {
        mValidationReady = true;
        mValidationOutputBuffer.clear();

        // Initialize the isolated parallel validation server on UDP port 57111 (virtual/sandboxed in scval)
        QString initScript = QStringLiteral(
            "(\n"
            "~valServer = Server(\\valServer, NetAddr(\"127.0.0.1\", 57111));\n"
            "~valServer.options.numOutputBusChannels = 2;\n"
            "~valServer.options.numInputBusChannels = 0;\n"
            "~valServer.options.memSize = 131072;\n"
            "Server.default = s = ~valServer;\n"
            "s.boot;\n"
            "\"__VAL_SERVER_BOOTED__\".postln;\n"
            "\"__VAL_INTERPRETER_READY__\".postln;\n"
            ")\n\x0c"
        );
        mValidationProcess->write(initScript.toUtf8());

        if (mValServerStatusLabel) {
            mValServerStatusLabel->setText(tr("✔ Ready (Port 57111)"));
            mValServerStatusLabel->setStyleSheet(
                "QLabel { background-color: #145a32; color: #2ecc71; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        }
        if (mXAutoAppendLog) {
            mXAutoAppendLog->append("<span style='color:#2ecc71;'>[VAL-SERVER]</span> Parallel validation interpreter + muted server (UDP 57111) ready.");
        }
        return;
    }

    if (!mValidationBusy) return;

    // 2. Check for completion markers during active validation
    bool hasValidMarker = mValidationOutputBuffer.contains("__VAL_VALID__");
    bool hasErrorMarker = mValidationOutputBuffer.contains("__VAL_ERROR__:");

    if (!hasValidMarker && !hasErrorMarker) {
        return;
    }

    // Even if __VAL_VALID__ was printed at the end of the wrapper, check if sclang posted any
    // ERROR: / syntax error / Exception during compilation or execution of the candidate file
    QString errDetails;
    QString fullTrace;
    bool capturingTrace = false;
    QStringList lines = mValidationOutputBuffer.split('\n');
    for (const QString& line : lines) {
        QString trimmed = line.trimmed();
        if (trimmed.startsWith("WARNING:", Qt::CaseInsensitive) || trimmed.startsWith("INFO:", Qt::CaseInsensitive))
            continue;
        if (trimmed.contains("__VAL_VALID__"))
            continue;
        bool isErrTrigger = trimmed.contains("__VAL_ERROR__:")
            || trimmed.startsWith("ERROR:", Qt::CaseInsensitive)
            || trimmed.startsWith("Lexing Error", Qt::CaseInsensitive)
            || trimmed.startsWith("Parse Error", Qt::CaseInsensitive)
            || trimmed.contains("syntax error", Qt::CaseInsensitive)
            || trimmed.startsWith("!");
        if (isErrTrigger) {
            errDetails += trimmed + "\n";
            capturingTrace = true;
        }
        if (capturingTrace && !trimmed.isEmpty()) {
            fullTrace += line + "\n";
        }
    }

    bool isValid = hasValidMarker && !hasErrorMarker && errDetails.isEmpty();
    QString finalErrorText = errDetails.trimmed();
    if (!fullTrace.trimmed().isEmpty()) {
        finalErrorText = errDetails.trimmed() + "\n" + fullTrace.trimmed();
    }
    if (!isValid && finalErrorText.isEmpty()) {
        finalErrorText = mValidationOutputBuffer.right(600).trimmed();
    }

    mValidationBusy = false;
    if (mValidationTimeoutTimer)
        mValidationTimeoutTimer->stop();

    if (mValServerStatusLabel) {
        if (isValid) {
            mValServerStatusLabel->setText(tr("✔ Passed (57111)"));
            mValServerStatusLabel->setStyleSheet(
                "QLabel { background-color: #145a32; color: #2ecc71; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
        } else {
            mValServerStatusLabel->setText(tr("✖ Validation Error"));
            mValServerStatusLabel->setStyleSheet(
                "QLabel { background-color: #641e16; color: #f1948a; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
            // Auto-open the validation console on failure so the user can immediately inspect the error
            if (mValServerConsoleToggleBtn && !mValServerConsoleToggleBtn->isChecked()) {
                mValServerConsoleToggleBtn->setChecked(true);
            }
        }
    }

    if (mValidationCallback) {
        auto cb = std::move(mValidationCallback);
        mValidationCallback = nullptr;
        cb(isValid, finalErrorText);
    }
    updateCancelButtonState();
    processValidationQueue();
    processXInstantRagQueue();
    processXAppendQueue();
    processRagVerifyQueue();
}

void AiAssistWidget::shiftActiveStreamOffsets(Document* doc, int insertPos, int deltaLen) {
    if (!doc || deltaLen == 0)
        return;
    if (mStreamDoc == doc && mStreamHasInserted && mStreamOuterStartPos >= insertPos) {
        mStreamOuterStartPos += deltaLen;
        mStreamStartPos += deltaLen;
        mStreamEndPos += deltaLen;
        mStreamOuterEndPos += deltaLen;
    }
    if (mXStreamDoc == doc && mXStreamOuterStart >= insertPos) {
        mXStreamOuterStart += deltaLen;
        mXStreamBlockStart += deltaLen;
    }
}

void AiAssistWidget::processValidationQueue() {
    if (mValidationBusy || mValidationQueue.isEmpty())
        return;
    ValidationRequest next = mValidationQueue.takeFirst();
    if (next.isRagBatch) {
        validateRagExecutableBlocksOnServer(next.execBlocks, next.consolidatedBlock, next.mode, std::move(next.callback));
    } else {
        validateCodeOnParallelServer(next.code, next.mode, std::move(next.callback), next.highPriority);
    }
}

void AiAssistWidget::validateCodeOnParallelServer(const QString& code, const QString& mode,
                                                  std::function<void(bool valid, const QString& errorMsg)> callback,
                                                  bool highPriority) {
    // If validation process is not ready yet, fall back to allowing execution so main post-window check catches errors
    if (!mValidationProcess || mValidationProcess->state() != QProcess::Running || !mValidationReady) {
        qWarning() << "[ValServer] Parallel validation server not ready; proceeding to main evaluation.";
        callback(true, QString());
        return;
    }

    // Never clobber an in-flight validation callback or temp file; serialize via priority queue
    if (mValidationBusy) {
        ValidationRequest req;
        req.code = code;
        req.mode = mode;
        req.isRagBatch = false;
        req.highPriority = highPriority;
        req.callback = std::move(callback);
        if (highPriority) {
            int insertIdx = 0;
            while (insertIdx < mValidationQueue.size() && mValidationQueue[insertIdx].highPriority)
                ++insertIdx;
            mValidationQueue.insert(insertIdx, std::move(req));
        } else {
            mValidationQueue.append(std::move(req));
        }
        return;
    }

    mValidationOutputBuffer.clear();
    mValidationBusy = true;
    mValidationCallback = std::move(callback);
    updateCancelButtonState();

    if (mValServerStatusLabel) {
        mValServerStatusLabel->setText(tr("● Validating %1...").arg(mode.toUpper()));
        mValServerStatusLabel->setStyleSheet(
            "QLabel { background-color: #1b4f72; color: #5dade2; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    }

    // Write candidate code to a temporary file for parallel validation.
    // Convert asynchronous `.waitForBoot(` to synchronous `.do(` and `s.sync;` to `nil;`
    // in the temporary validation file so that the entire setup body inside `s.waitForBoot({ ... })`
    // (SynthDefs, Ndefs, Pbindefs, Tdef setup, MIDIdefs, and stray `.wait` checks) executes
    // synchronously inside `try { fn.value; }` before `__VAL_VALID__` is printed.
    QString valCode = code;
    valCode.replace(QRegularExpression("\\.\\s*waitForBoot\\s*\\("), QStringLiteral(".do("));
    valCode.replace(QRegularExpression("\\b(?:s|Server\\.default)\\s*\\.\\s*sync\\s*;"), QStringLiteral("nil;"));

    QString tempPath = QDir::tempPath() + "/sc_val_candidate.scd";
    QFile tempFile(tempPath);
    if (tempFile.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
        tempFile.write(valCode.toUtf8());
        tempFile.close();
    }

    QString escapedPath = tempPath;
    escapedPath.replace("\\", "/");

    // In the parallel validation sclang (-i scval):
    // 1. thisProcess.interpreter.compileFile(path) verifies syntax + var ordering + literals.
    // 2. Executing fn.value inside try { ... } verifies runtime execution, SynthDef UGen graph
    //    compilation, Ndef/Pbindef/Tdef setup, s.waitForBoot blocks, and GUI construction synchronously
    //    without opening hardware audio streams, MIDI ports, or visible windows.
    QString cleanupCmd = (mode == "append")
        ? QStringLiteral("Window.closeAll;")
        : QStringLiteral("CmdPeriod.run; Ndef.clear; Pdef.removeAll; Tdef.removeAll; MIDIdef.freeAll; Window.closeAll;");

    QString wrapper = QStringLiteral(
        "try {\n"
        "    var fn = thisProcess.interpreter.compileFile(\"%1\");\n"
        "    if(fn.isNil) {\n"
        "        \"__VAL_ERROR__: Syntax / compile error in generated code\".postln;\n"
        "    } {\n"
        "        fn.value;\n"
        "        try { %2 } { };\n"
        "        \"__VAL_VALID__\".postln;\n"
        "    };\n"
        "} { |err|\n"
        "    try { %2 } { };\n"
        "    (\"__VAL_ERROR__: \" ++ err.errorString).postln;\n"
        "};\n\x0c"
    ).arg(escapedPath, cleanupCmd);

    mValidationProcess->write(wrapper.toUtf8());
    mValidationTimeoutTimer->start(4500);
}

void AiAssistWidget::enqueueRagCandidate(const QString& code, const QString& prompt,
                                         const QString& hintMode, bool alreadyValidatedGate1) {
    if (code.trimmed().isEmpty())
        return;
    mRagVerifyQueue.enqueue({ code, prompt, hintMode, alreadyValidatedGate1 });
    processRagVerifyQueue();
}

void AiAssistWidget::processRagVerifyQueue() {
    if (mRagVerifyInFlight || mRagVerifyQueue.isEmpty())
        return;
    // Never start background RAG verification while user-facing X-Append or Append jobs are queued or in flight
    if (mDaemonBusy || mCurrentProcess != nullptr || mValidationBusy
        || mXErrorCheckInFlight || mWaitingForErrorCheck
        || !mXAppendQueue.isEmpty() || !mAppendQueue.isEmpty())
        return;
    if (!mDaemonReady)
        return;

    mRagVerifyInFlight = true;
    PendingRagCandidate item = mRagVerifyQueue.dequeue();
    mActiveRagCandidate = item;

    auto finishItem = [this]() {
        mActiveRagCandidate = PendingRagCandidate();
        mRagVerifyInFlight = false;
        updateCancelButtonState();
        processAppendQueue();
        processXAppendQueue();
        processRagVerifyQueue();
    };

    auto runPrepareAndGate2 = [this, item, finishItem]() {
        if (mDaemonBusy || mCurrentProcess != nullptr) {
            mRagVerifyQueue.prepend(item);
            mActiveRagCandidate = PendingRagCandidate();
            mRagVerifyInFlight = false;
            return;
        }
        QJsonObject prepData;
        prepData["code"] = item.code;
        prepData["mode"] = item.hintMode;

        runBackendCommand("prepare_rag_block", prepData, [this, item, finishItem](const QJsonObject& prepRes) {
            if (!prepRes["is_rag_eligible"].toBool(false)) {
                finishItem();
                return;
            }
            QString detectedMode = prepRes["detected_mode"].toString("append");
            QJsonArray execArr = prepRes["executable_blocks"].toArray();
            QStringList execBlocks;
            for (const QJsonValue& v : execArr) {
                QString b = v.toString();
                if (!b.trimmed().isEmpty()) execBlocks.append(b);
            }
            if (execBlocks.isEmpty()) {
                finishItem();
                return;
            }
            QString consolidated = prepRes["consolidated_block"].toString();

            validateRagExecutableBlocksOnServer(
                execBlocks,
                consolidated,
                detectedMode,
                [this, item, detectedMode, execArr, finishItem](bool valid, const QString& valErr) {
                    if (!valid && !item.alreadyValidatedGate1) {
                        qWarning() << "[RAG-Feeder] Gate 2 validation rejected block (" << detectedMode << "):" << valErr.left(180);
                        finishItem();
                        return;
                    }
                    if (!valid && item.alreadyValidatedGate1) {
                        qWarning() << "[RAG-Feeder] Gate 2 validation failed for Gate-1 verified block (" << detectedMode
                                   << "); keeping as Pending Val for shutdown RAG feeder:" << valErr.left(180);
                    }
                    const bool verifiedOnServer = valid && (mValidationProcess && mValidationProcess->state() == QProcess::Running && mValidationReady);
                    QJsonObject qData;
                    qData["code"] = item.code;
                    qData["prompt"] = item.prompt;
                    qData["origin_mode"] = item.hintMode;
                    qData["detected_mode"] = detectedMode;
                    qData["executable_blocks"] = execArr;
                    qData["val_server_verified"] = verifiedOnServer;

                    if (mDaemonBusy || mCurrentProcess != nullptr) {
                        PendingRagCandidate verifiedItem = item;
                        verifiedItem.alreadyValidatedGate1 = true;
                        mRagVerifyQueue.prepend(verifiedItem);
                        mActiveRagCandidate = PendingRagCandidate();
                        mRagVerifyInFlight = false;
                        return;
                    }
                    runBackendCommand("queue_rag_block", qData, [this, finishItem](const QJsonObject& qRes) {
                        QString st = qRes["status"].toString();
                        QString detMode = qRes["detected_mode"].toString("append");
                        int nExec = qRes["num_exec_blocks"].toInt(1);
                        int nChunks = qRes["num_chunks"].toInt(1);
                        qDebug() << "[RAG-Feeder] Queued block:" << st
                                 << "| mode:" << detMode
                                 << "| exec_blocks:" << nExec;
                        if (st == QStringLiteral("queued")) {
                            const bool isVerified = qRes["val_server_verified"].toBool(false);
                            if (mXAutoAppendLog) {
                                if (isVerified) {
                                    mXAutoAppendLog->append(
                                        QString("<span style='color:#1abc9c;'>[RAG-FEEDER \xE2\x9C\x94]</span> Queued verified <b>%1</b> block (%2 executable () block(s), %3 chunk(s)) for shutdown failsafe KB prompt")
                                            .arg(detMode.toUpper()).arg(nExec).arg(nChunks));
                                } else {
                                    mXAutoAppendLog->append(
                                        QString("<span style='color:#f39c12;'>[RAG-FEEDER \xE2\x9A\xA0]</span> Queued <b>%1</b> block (%2 executable () block(s), %3 chunk(s)) — pending shutdown validation")
                                            .arg(detMode.toUpper()).arg(nExec).arg(nChunks));
                                }
                            }
                        } else if (st == QStringLiteral("duplicate") || st == QStringLiteral("duplicate_on_disk")) {
                            ++mSessionDuplicateRagCount;
                            if (mXAutoAppendLog) {
                                mXAutoAppendLog->append(
                                    QString("<span style='color:#95a5a6;'>[RAG-FEEDER]</span> Verified <b>%1</b> block already present in failsafe-%1.scd (deduplicated)")
                                        .arg(detMode));
                            }
                        }
                        finishItem();
                    });
                });
        });
    };

    if (!item.alreadyValidatedGate1 && mValidationProcess && mValidationProcess->state() == QProcess::Running && mValidationReady) {
        validateCodeOnParallelServer(item.code, item.hintMode, [runPrepareAndGate2, finishItem](bool valid, const QString& err) {
            if (!valid) {
                qWarning() << "[RAG-Feeder] Gate 1 validation rejected block:" << err.left(180);
                finishItem();
                return;
            }
            runPrepareAndGate2();
        });
    } else {
        runPrepareAndGate2();
    }
}

void AiAssistWidget::validateRagExecutableBlocksOnServer(
    const QStringList& execBlocks,
    const QString& consolidatedBlock,
    const QString& mode,
    std::function<void(bool valid, const QString& errorMsg)> callback)
{
    if (!mValidationProcess || mValidationProcess->state() != QProcess::Running || !mValidationReady) {
        // Validation server unavailable right now; Python shutdown scval batch verifier will handle it
        callback(true, QString());
        return;
    }

    if (mValidationBusy) {
        ValidationRequest req;
        req.execBlocks = execBlocks;
        req.consolidatedBlock = consolidatedBlock;
        req.mode = mode;
        req.isRagBatch = true;
        req.highPriority = false;
        req.callback = std::move(callback);
        mValidationQueue.append(std::move(req));
        return;
    }

    mValidationOutputBuffer.clear();
    mValidationBusy = true;
    mValidationCallback = std::move(callback);
    updateCancelButtonState();

    if (mValServerStatusLabel) {
        mValServerStatusLabel->setText(tr("● Verifying RAG %1...").arg(mode.toUpper()));
        mValServerStatusLabel->setStyleSheet(
            "QLabel { background-color: #1b4f72; color: #5dade2; padding: 1px 6px; border-radius: 3px; font-size: 9px; font-weight: bold; }");
    }

    auto sanitizeForVal = [](QString src) {
        src.replace(QRegularExpression("\\.\\s*waitForBoot\\s*\\("), QStringLiteral(".do("));
        src.replace(QRegularExpression("\\b(?:s|Server\\.default)\\s*\\.\\s*sync\\s*;"), QStringLiteral("nil;"));
        return src;
    };

    QStringList execStmts;
    for (int i = 0; i < execBlocks.size(); ++i) {
        QString blkPath = QDir::tempPath() + QString("/sc_val_rag_blk_%1.scd").arg(i);
        QFile bf(blkPath);
        if (bf.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
            bf.write(sanitizeForVal(execBlocks[i]).toUtf8());
            bf.close();
        }
        blkPath.replace("\\", "/");
        execStmts << QStringLiteral(
            "fn = thisProcess.interpreter.compileFile(\"%1\"); "
            "if(fn.isNil) { ok = false; \"__VAL_ERROR__: Syntax/compile error in extracted () block\".postln } { fn.value };"
        ).arg(blkPath);
    }

    QString cleanupCmd = QStringLiteral("CmdPeriod.run; Ndef.clear; Pdef.removeAll; Tdef.removeAll; MIDIdef.freeAll; Window.closeAll;");
    QString consStmt;
    if (!consolidatedBlock.trimmed().isEmpty()) {
        QString consPath = QDir::tempPath() + QStringLiteral("/sc_val_rag_consolidated.scd");
        QFile cf(consPath);
        if (cf.open(QIODevice::WriteOnly | QIODevice::Truncate | QIODevice::Text)) {
            cf.write(sanitizeForVal(consolidatedBlock).toUtf8());
            cf.close();
        }
        consPath.replace("\\", "/");
        consStmt = QStringLiteral(
            "try { %1 } { }; "
            "fn = thisProcess.interpreter.compileFile(\"%2\"); "
            "if(fn.isNil) { ok = false; \"__VAL_ERROR__: Syntax/compile error in consolidated RAG block\".postln } { fn.value };"
        ).arg(cleanupCmd, consPath);
    }

    QString wrapper = QStringLiteral(
        "try {\n"
        "    var fn, ok = true;\n"
        "    %1\n"
        "    %2\n"
        "    try { %3 } { };\n"
        "    if(ok) { \"__VAL_VALID__\".postln };\n"
        "} { |err|\n"
        "    try { %3 } { };\n"
        "    (\"__VAL_ERROR__: \" ++ err.errorString).postln;\n"
        "};\n\x0c"
    ).arg(execStmts.join(" "), consStmt, cleanupCmd);

    mValidationProcess->write(wrapper.toUtf8());
    mValidationTimeoutTimer->start(6000);
}

void AiAssistWidget::evaluateCodeBlocks(const QString& evalCode) {
    QString code = evalCode;
    code.replace(QChar(0x2029), QChar('\n'));

    QStringList blocks;
    int depth = 0;
    int blockStart = -1;
    bool inLineComment = false;
    bool inBlockComment = false;
    bool inString = false;
    QChar stringChar;

    for (int i = 0; i < code.length(); i++) {
        QChar c = code[i];
        QChar next = (i + 1 < code.length()) ? code[i + 1] : QChar();

        if (inLineComment) {
            if (c == '\n') inLineComment = false;
            continue;
        }
        if (inBlockComment) {
            if (c == '*' && next == '/') { inBlockComment = false; i++; }
            continue;
        }
        if (inString) {
            if (c == stringChar) inString = false;
            continue;
        }
        if (c == '/' && next == '/') { inLineComment = true; i++; continue; }
        if (c == '/' && next == '*') { inBlockComment = true; i++; continue; }
        if (c == '"' || c == '\'') { inString = true; stringChar = c; continue; }

        if (c == '(') {
            if (depth == 0) blockStart = i;
            depth++;
        } else if (c == ')') {
            depth--;
            if (depth == 0 && blockStart >= 0) {
                blocks.append(code.mid(blockStart, i - blockStart + 1));
                blockStart = -1;
            }
        }
    }

    if (blocks.size() > 1) {
        qDebug() << "[AiAssist] Splitting" << blocks.size() << "top-level () blocks for evaluation";
        for (const QString& block : blocks) {
            Main::evaluateCode(block);
        }
    } else {
        Main::evaluateCode(code);
    }
}

// ============================================================================
// Microphone Input & Design MIDI Controller Selection
// ============================================================================

void AiAssistWidget::refreshAudioInputDevices() {
    if (!mDaemonProcess || mDaemonProcess->state() != QProcess::Running || !mDaemonReady)
        return;
    QJsonObject cmd;
    cmd["command"] = QStringLiteral("list_audio_inputs");
    mDaemonProcess->write(QJsonDocument(cmd).toJson(QJsonDocument::Compact) + "\n");
}

void AiAssistWidget::populateMicCombos(const QJsonObject& payload) {
    QSettings settings(QStringLiteral("SuperCollider"), QStringLiteral("AiAssist"));
    const QString savedMicName = settings.value(QStringLiteral("sttMicDeviceName")).toString().trimmed();
    const int savedMicIdx = settings.value(QStringLiteral("sttMicDeviceIndex"), -1).toInt();

    const QString autoName = payload["auto_name"].toString();
    const QString autoLabel = autoName.isEmpty()
        ? tr("Auto (Best Hardware Mic)")
        : tr("Auto (%1)").arg(autoName);

    const QJsonArray devices = payload["devices"].toArray();

    auto fillCombo = [&](QComboBox* combo) {
        if (!combo) return;
        combo->blockSignals(true);
        combo->clear();
        combo->addItem(autoLabel, -1);

        int matchIdx = 0;
        for (const QJsonValue& v : devices) {
            const QJsonObject d = v.toObject();
            const int idx = d["index"].toInt(-1);
            const QString name = d["name"].toString();
            const QString api = d["host_api"].toString();
            const bool isVirt = d["is_virtual"].toBool(false);
            if (idx < 0 || name.isEmpty())
                continue;

            QString display = name;
            if (!api.isEmpty() && !api.contains(QStringLiteral("MME"), Qt::CaseInsensitive))
                display += QString(" [%1]").arg(api);
            if (isVirt)
                display += tr(" [Virtual]");

            combo->addItem(display, idx);
            combo->setItemData(combo->count() - 1, name, Qt::UserRole + 1);

            if (!savedMicName.isEmpty() && name == savedMicName) {
                matchIdx = combo->count() - 1;
            } else if (matchIdx == 0 && savedMicIdx >= 0 && idx == savedMicIdx && savedMicName.isEmpty()) {
                matchIdx = combo->count() - 1;
            }
        }
        combo->setCurrentIndex(matchIdx);
        combo->blockSignals(false);
    };

    mUpdatingDeviceCombos = true;
    fillCombo(mDictMicCombo);
    fillCombo(mXDictMicCombo);
    mUpdatingDeviceCombos = false;
}

void AiAssistWidget::onMicSelectionChanged(QComboBox* sourceCombo) {
    if (mUpdatingDeviceCombos || !sourceCombo)
        return;

    const int idx = sourceCombo->currentData().toInt();
    const QString rawName = (idx >= 0)
        ? sourceCombo->currentData(Qt::UserRole + 1).toString()
        : QString();

    QSettings settings(QStringLiteral("SuperCollider"), QStringLiteral("AiAssist"));
    settings.setValue(QStringLiteral("sttMicDeviceIndex"), idx);
    settings.setValue(QStringLiteral("sttMicDeviceName"), rawName);

    QComboBox* peer = (sourceCombo == mXDictMicCombo) ? mDictMicCombo : mXDictMicCombo;
    if (peer) {
        mUpdatingDeviceCombos = true;
        int peerIdx = peer->findData(idx);
        if (peerIdx >= 0)
            peer->setCurrentIndex(peerIdx);
        mUpdatingDeviceCombos = false;
    }

    if (mXAutoAppendLog && sourceCombo == mXDictMicCombo) {
        mXAutoAppendLog->append(QString("<span style='color:#5dade2;'>[STT MIC]</span> Selected: %1")
            .arg(sourceCombo->currentText().toHtmlEscaped()));
    }
    QJsonObject traceObj;
    traceObj["mic_index"] = idx;
    traceObj["mic_name"] = rawName;
    traceObj["display_label"] = sourceCombo->currentText();
    traceObj["mode"] = (idx >= 0) ? QStringLiteral("manual") : QStringLiteral("auto");
    logPerformanceTraceEvent(
        QStringLiteral("stt_mic_selected"),
        traceObj,
        QString("STT Mic selected: `%1` (idx=%2)").arg(sourceCombo->currentText()).arg(idx),
        true);
}

void AiAssistWidget::onNoiseReductionChanged(QComboBox* sourceCombo) {
    if (mUpdatingDeviceCombos || !sourceCombo)
        return;

    const QString mode = sourceCombo->currentData().toString();
    QSettings settings(QStringLiteral("SuperCollider"), QStringLiteral("AiAssist"));
    settings.setValue(QStringLiteral("sttNoiseReductionMode"), mode);

    QComboBox* peer = (sourceCombo == mXDictNrCombo) ? mDictNrCombo : mXDictNrCombo;
    if (peer) {
        mUpdatingDeviceCombos = true;
        int peerIdx = peer->findData(mode);
        if (peerIdx >= 0)
            peer->setCurrentIndex(peerIdx);
        mUpdatingDeviceCombos = false;
    }

    if (mDaemonProcess && mDaemonReady) {
        QJsonObject cmd;
        cmd["command"] = QStringLiteral("set_noise_reduction");
        cmd["mode"] = mode;
        QJsonDocument jsonDoc(cmd);
        mDaemonProcess->write(jsonDoc.toJson(QJsonDocument::Compact) + "\n");
    }

    const QString logMsg = QString("<span style='color:#5dade2;'>[STT NR]</span> Mode: <b>%1</b>")
        .arg(sourceCombo->currentText().toHtmlEscaped());
    if (mXAutoAppendLog) mXAutoAppendLog->append(logMsg);
    if (mAutoAppendLog) mAutoAppendLog->append(logMsg);
}

void AiAssistWidget::refreshDesignMidiControllers() {
    ScProcess* sc = Main::scProcess();
    if (!sc || sc->state() != QProcess::Running)
        return;
    sc->sendRequest(QStringLiteral("midi"), QStringLiteral("designMidiList"), QString());
}

void AiAssistWidget::populateDesignMidiCombos(const QString& yamlData) {
    QList<QPair<QString, QString>> items;
    items.append(qMakePair(tr("Auto (loopMIDI / BeatStep / HW)"), QStringLiteral("auto")));
    items.append(qMakePair(tr("All MIDI Controllers (Omni)"), QStringLiteral("omni")));

    try {
        const YAML::Node root = YAML::Load(yamlData.toStdString());
        if (root && root.IsSequence()) {
            for (std::size_t i = 0; i < root.size(); ++i) {
                const YAML::Node row = root[i];
                if (!row.IsSequence() || row.size() < 3)
                    continue;
                const qint64 uid = row[0].as<qint64>();
                const QString dev = QString::fromStdString(row[1].as<std::string>());
                const QString name = QString::fromStdString(row[2].as<std::string>());
                QString label = (dev == name || name.isEmpty())
                    ? dev
                    : QString("%1 (%2)").arg(dev, name);
                if (label.isEmpty())
                    label = QString("MIDI Source %1").arg(uid);
                const QString spec = QString("uid:%1|%2").arg(uid).arg(dev);
                items.append(qMakePair(label, spec));
            }
        }
    } catch (...) {
    }

    mDesignMidiItems = items;
    QSettings settings(QStringLiteral("SuperCollider"), QStringLiteral("AiAssist"));
    const QString savedSpec = settings.value(QStringLiteral("designMidiSpec"), QStringLiteral("auto")).toString();
    const QString savedLabel = settings.value(QStringLiteral("designMidiLabel")).toString();

    QString activeSpec = QStringLiteral("auto");
    mUpdatingDeviceCombos = true;
    if (mXDesignMidiCombo) {
        mXDesignMidiCombo->blockSignals(true);
        mXDesignMidiCombo->clear();
        for (const auto& pair : items) {
            mXDesignMidiCombo->addItem(pair.first, pair.second);
        }
        int idx = mXDesignMidiCombo->findData(savedSpec);
        if (idx < 0 && !savedLabel.isEmpty()) {
            for (int i = 0; i < mXDesignMidiCombo->count(); ++i) {
                if (mXDesignMidiCombo->itemText(i) == savedLabel) {
                    idx = i;
                    break;
                }
            }
        }
        if (idx < 0) idx = 0;
        mXDesignMidiCombo->setCurrentIndex(idx);
        activeSpec = mXDesignMidiCombo->currentData().toString();
        mXDesignMidiCombo->blockSignals(false);
    }
    mUpdatingDeviceCombos = false;

    applySelectedDesignMidiToLang(activeSpec);
    emit designMidiSourcesUpdated(items, activeSpec);
}

void AiAssistWidget::applySelectedDesignMidiToLang(const QString& spec) {
    ScProcess* sc = Main::scProcess();
    if (!sc || sc->state() != QProcess::Running)
        return;
    sc->sendRequest(QStringLiteral("midi"), QStringLiteral("designMidiSelect"), spec.isEmpty() ? QStringLiteral("auto") : spec);
}

void AiAssistWidget::onDesignMidiSelectionChanged(const QString& spec) {
    QSettings settings(QStringLiteral("SuperCollider"), QStringLiteral("AiAssist"));
    settings.setValue(QStringLiteral("designMidiSpec"), spec);
    if (mXDesignMidiCombo) {
        settings.setValue(QStringLiteral("designMidiLabel"), mXDesignMidiCombo->currentText());
    }

    applySelectedDesignMidiToLang(spec);
    emit designMidiControllerSelected(spec);

    if (mXAutoAppendLog && mXDesignMidiCombo) {
        mXAutoAppendLog->append(QString("<span style='color:#d35400;'>[DESIGN MIDI]</span> Controller: %1")
            .arg(mXDesignMidiCombo->currentText().toHtmlEscaped()));
    }
}

void AiAssistWidget::onSelectDesignMidiFromOutside(const QString& spec) {
    if (!mXDesignMidiCombo)
        return;
    mUpdatingDeviceCombos = true;
    int idx = mXDesignMidiCombo->findData(spec);
    if (idx >= 0)
        mXDesignMidiCombo->setCurrentIndex(idx);
    mUpdatingDeviceCombos = false;
    onDesignMidiSelectionChanged(spec);
}

void AiAssistWidget::logPerformanceTraceEvent(const QString& eventType, const QJsonObject& data,
                                              const QString& markdownSummary, bool writeMarkdownNote) {
    if (!mDaemonProcess || mDaemonProcess->state() != QProcess::Running || !mDaemonReady)
        return;

    QJsonObject cmd;
    cmd["command"] = QStringLiteral("log_performance_event");
    cmd["event_type"] = eventType;
    cmd["data"] = data;
    cmd["write_markdown_note"] = writeMarkdownNote;
    if (!markdownSummary.isEmpty())
        cmd["markdown_summary"] = markdownSummary;
    if (Document* doc = Main::instance()->documentManager()->activeDocument()) {
        if (!doc->filePath().isEmpty())
            cmd["active_file"] = doc->filePath();
    }
    mDaemonProcess->write(QJsonDocument(cmd).toJson(QJsonDocument::Compact) + "\n");
}

} // namespace ScIDE




