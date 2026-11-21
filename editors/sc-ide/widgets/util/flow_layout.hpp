/*
    SuperCollider Qt IDE — Responsive FlowLayout
    Copyright (c) 2026 SuperCollider AI-Assist Contributors

    This program is free software; you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation; either version 2 of the License, or
    (at your option) any later version.
*/

#pragma once

#include <QLayout>
#include <QRect>
#include <QStyle>
#include <QVector>
#include <QWidget>

namespace ScIDE {

/**
 * @brief A wrapping horizontal layout that arranges items left-to-right and
 *        wraps onto additional rows when the available width is narrower.
 *
 * Unlike QHBoxLayout, minimumSize() is bounded by the single widest item rather
 * than the sum of all items, preventing dock widgets from overflowing or
 * overlapping neighboring panels when space is tight.
 */
class FlowLayout : public QLayout {
public:
    explicit FlowLayout(QWidget* parent = nullptr, int margin = -1, int hSpacing = -1, int vSpacing = -1)
        : QLayout(parent), mHSpacing(hSpacing), mVSpacing(vSpacing) {
        if (margin >= 0)
            setContentsMargins(margin, margin, margin, margin);
        if (parent) {
            QSizePolicy sp = parent->sizePolicy();
            sp.setHeightForWidth(true);
            sp.setVerticalPolicy(QSizePolicy::Minimum);
            parent->setSizePolicy(sp);
        }
    }

    ~FlowLayout() override {
        QLayoutItem* item;
        while ((item = takeAt(0)) != nullptr)
            delete item;
    }

    void addItem(QLayoutItem* item) override { mItemList.append(item); }

    int horizontalSpacing() const {
        return (mHSpacing >= 0) ? mHSpacing : smartSpacing(QStyle::PM_LayoutHorizontalSpacing);
    }

    int verticalSpacing() const {
        return (mVSpacing >= 0) ? mVSpacing : smartSpacing(QStyle::PM_LayoutVerticalSpacing);
    }

    Qt::Orientations expandingDirections() const override { return {}; }
    bool hasHeightForWidth() const override { return true; }

    int heightForWidth(int width) const override {
        return doLayout(QRect(0, 0, width, 0), true);
    }

    int count() const override { return mItemList.size(); }

    QLayoutItem* itemAt(int index) const override {
        return mItemList.value(index, nullptr);
    }

    QLayoutItem* takeAt(int index) override {
        if (index >= 0 && index < mItemList.size())
            return mItemList.takeAt(index);
        return nullptr;
    }

    QSize minimumSize() const override {
        QSize size(0, 0);
        for (const QLayoutItem* item : mItemList) {
            if (item->isEmpty())
                continue;
            size = size.expandedTo(item->minimumSize());
        }
        const QMargins margins = contentsMargins();
        size += QSize(margins.left() + margins.right(), margins.top() + margins.bottom());
        return size;
    }

    QSize sizeHint() const override {
        int totalW = 0;
        int maxH = 0;
        int visibleCount = 0;
        const int hSpace = qMax(0, horizontalSpacing());
        for (const QLayoutItem* item : mItemList) {
            if (item->isEmpty())
                continue;
            const QSize s = item->sizeHint();
            if (visibleCount > 0)
                totalW += hSpace;
            totalW += s.width();
            maxH = qMax(maxH, s.height());
            ++visibleCount;
        }
        const QMargins margins = contentsMargins();
        return QSize(totalW + margins.left() + margins.right(),
                     maxH + margins.top() + margins.bottom());
    }

    void setGeometry(const QRect& rect) override {
        QLayout::setGeometry(rect);
        doLayout(rect, false);
    }

private:
    int doLayout(const QRect& rect, bool testOnly) const {
        const QMargins margins = contentsMargins();
        const QRect effectiveRect = rect.adjusted(margins.left(), margins.top(), -margins.right(), -margins.bottom());
        const int maxX = effectiveRect.right();
        const int spaceX = qMax(0, horizontalSpacing());
        const int spaceY = qMax(0, verticalSpacing());

        struct PlacedItem {
            QLayoutItem* item;
            int x;
            QSize size;
        };

        int y = effectiveRect.y();
        int x = effectiveRect.x();
        int lineHeight = 0;
        QVector<PlacedItem> currentLine;

        auto flushLine = [&]() {
            if (!testOnly) {
                for (const PlacedItem& p : currentLine) {
                    const int itemY = y + (lineHeight - p.size.height()) / 2;
                    p.item->setGeometry(QRect(QPoint(p.x, itemY), p.size));
                }
            }
            currentLine.clear();
        };

        for (QLayoutItem* item : mItemList) {
            if (item->isEmpty())
                continue;

            QSize sz = item->sizeHint();
            // Clamp overly wide single items to available width if possible
            if (effectiveRect.width() > 0 && sz.width() > effectiveRect.width()) {
                sz.setWidth(qMax(item->minimumSize().width(), effectiveRect.width()));
            }

            const int nextX = x + sz.width();
            if (!currentLine.isEmpty() && nextX > maxX + 1) {
                flushLine();
                x = effectiveRect.x();
                y += lineHeight + spaceY;
                lineHeight = 0;
            }

            currentLine.append({ item, x, sz });
            x += sz.width() + spaceX;
            lineHeight = qMax(lineHeight, sz.height());
        }

        flushLine();
        return y + lineHeight - rect.y() + margins.bottom();
    }

    int smartSpacing(QStyle::PixelMetric pm) const {
        QObject* p = parent();
        if (!p)
            return -1;
        if (p->isWidgetType()) {
            QWidget* pw = static_cast<QWidget*>(p);
            return pw->style()->pixelMetric(pm, nullptr, pw);
        }
        return static_cast<QLayout*>(p)->spacing();
    }

    QVector<QLayoutItem*> mItemList;
    int mHSpacing;
    int mVSpacing;
};

} // namespace ScIDE
