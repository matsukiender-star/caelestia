// Which delegates exist: created near the viewport, destroyed away from it.
#include <qqmlcontext.h>

#include <algorithm>

#include "lazylistview.hpp"

namespace {

constexpr int k_asyncBatchCreate = 2;
constexpr int k_asyncBatchDestroy = 4;

} // namespace

namespace caelestia::components {

using Qt::StringLiterals::operator""_s;

void LazyListView::syncDelegates() {
    const auto [first, last] = computeVisibleRange();

    QSet<int> visibleIndices;
    if (first >= 0) {
        for (int i = first; i <= last; ++i)
            visibleIndices.insert(i);
    }

    const auto toRemove = delegatesOutsideViewport(visibleIndices, effectiveViewport());
    const int destroyed =
        destroyDelegates(toRemove, m_asynchronous ? k_asyncBatchDestroy : static_cast<int>(toRemove.size()));

    const auto toCreate = missingDelegates(first, last);
    const int created =
        createDelegates(toCreate, m_asynchronous ? k_asyncBatchCreate : static_cast<int>(toCreate.size()));

    const bool workRemains = m_asynchronous && (destroyed < static_cast<int>(toRemove.size()) ||
                                                   created < static_cast<int>(toCreate.size()));
    if (created > 0 || workRemains)
        polish();
}

QList<int> LazyListView::delegatesOutsideViewport(const QSet<int>& keep, const QRectF& viewport) const {
    QList<int> outside;

    for (auto it = m_delegates.constBegin(); it != m_delegates.constEnd(); ++it) {
        if (keep.contains(it.key()))
            continue;

        if (!it->item || viewport.isEmpty()) {
            outside.append(it.key());
            continue;
        }

        const qreal itemTop = it->item->y();
        const qreal itemBottom = itemTop + delegateVisibleHeight(it->item);
        if (itemBottom < viewport.top() || itemTop > viewport.bottom())
            outside.append(it.key());
    }

    return outside;
}

QList<int> LazyListView::missingDelegates(int first, int last) const {
    if (first < 0)
        return {};

    QList<int> missing;
    for (int i = first; i <= last; ++i) {
        if (!m_delegates.contains(i))
            missing.append(i);
    }

    return missing;
}

int LazyListView::destroyDelegates(const QList<int>& indices, int budget) {
    // Take entries out of the maps first so destruction cannot observe
    // a delegate that is already unreachable from the view.
    QVector<DelegateEntry> removed;
    removed.reserve(std::min(budget, static_cast<int>(indices.size())));

    for (const int idx : indices) {
        if (static_cast<int>(removed.size()) >= budget)
            break;

        auto entry = m_delegates.take(idx);
        if (entry.item)
            m_itemToIndex.remove(entry.item);
        removed.append(std::move(entry));
    }

    for (auto& entry : removed)
        destroyDelegate(entry);

    return static_cast<int>(removed.size());
}

int LazyListView::createDelegates(const QList<int>& indices, int budget) {
    int created = 0;

    for (const int idx : indices) {
        if (created >= budget)
            break;

        auto entry = createDelegate(idx);
        if (!entry.item)
            continue;

        entry.pendingInsert = true;
        entry.item->setY(m_layout[idx].targetY - m_contentY);
        updateLayoutY(entry.item, idx);
        m_itemToIndex.insert(entry.item, idx);
        m_delegates.insert(idx, entry);
        ++created;
    }

    return created;
}

LazyListView::DelegateEntry LazyListView::createDelegate(int modelIndex) {
    DelegateEntry entry;
    entry.modelIndex = modelIndex;

    if (!m_delegate || !m_model)
        return entry;

    // Use the delegate component's creation context for beginCreate
    // so bound components (pragma ComponentBehavior: Bound) are accepted.
    auto* compContext = m_delegate->creationContext();
    if (!compContext)
        compContext = qmlContext(this);
    if (!compContext)
        return entry;

    auto* obj = m_delegate->beginCreate(compContext);
    entry.item = qobject_cast<QQuickItem*>(obj);

    if (!entry.item) {
        if (obj)
            m_delegate->completeCreate();
        delete obj;
        return entry;
    }

    const auto props = delegateProperties(modelIndex);
    QVariantMap initialProps;
    for (const auto& [name, value] : props)
        initialProps.insert(name, value);
    m_delegate->setInitialProperties(entry.item, initialProps);

    entry.item->setParentItem(this);
    entry.item->setWidth(width());

    if (modelIndex < static_cast<int>(m_layout.size()) && m_layout[modelIndex].isNew) {
        auto* attached = attachedForCreate(entry.item);
        if (attached)
            attached->setAdding(true);
    }

    m_delegate->completeCreate();

    entry.item->setVisible(false);

    connectDelegate(entry);

    return entry;
}

void LazyListView::connectDelegate(const DelegateEntry& entry) {
    auto* item = entry.item;

    connect(item, &QQuickItem::implicitHeightChanged, this, [this, item] {
        onDelegateHeightChanged(item);
    });

    auto* attached = attachedFor(item);
    if (!attached)
        return;

    connect(attached, &LazyListViewAttached::preferredHeightChanged, this, [this, item] {
        onDelegateHeightChanged(item);
    });
    connect(attached, &LazyListViewAttached::visibleHeightChanged, this, [this] {
        polish();
    });
    connect(attached, &LazyListViewAttached::readyChanged, this, [this, item] {
        onDelegateReady(item);
    });
}

int LazyListView::indexOfDelegate(QQuickItem* item) const {
    const auto indexIt = m_itemToIndex.constFind(item);
    if (indexIt == m_itemToIndex.constEnd())
        return -1;

    const int idx = indexIt.value();
    const auto delegateIt = m_delegates.constFind(idx);
    if (delegateIt == m_delegates.constEnd() || delegateIt->item != item)
        return -1;

    return idx;
}

void LazyListView::onDelegateHeightChanged(QQuickItem* item) {
    if (!isDelegateReady(item))
        return;

    const int idx = indexOfDelegate(item);
    if (idx < 0 || idx >= static_cast<int>(m_layout.size()))
        return;

    const qreal h = delegateHeight(item);
    if (qFuzzyCompare(m_layout[idx].height + 1.0, h + 1.0))
        return;

    const auto previous = setKnownHeight(idx, h);
    if (previous.wasKnown)
        adjustViewportIfAbove(idx, item, h - previous.previousHeight);

    scheduleRelayout();
}

void LazyListView::onDelegateReady(QQuickItem* item) {
    if (!isDelegateReady(item))
        return;

    const int idx = indexOfDelegate(item);
    if (idx < 0 || idx >= static_cast<int>(m_layout.size()))
        return;

    const qreal h = delegateHeight(item);
    const auto previous = setKnownHeight(idx, h);
    if (!qFuzzyCompare(h + 1.0, previous.previousHeight + 1.0))
        adjustViewportIfAbove(idx, item, h - previous.previousHeight);

    polish();
}

void LazyListView::destroyDelegate(DelegateEntry& entry) {
    if (entry.item) {
        entry.item->setParentItem(nullptr);
        entry.item->setVisible(false);
        entry.item->deleteLater();
        entry.item = nullptr;
    }
}

LazyListView::PropertyList LazyListView::delegateProperties(int modelIndex) const {
    PropertyList props;
    if (!m_model)
        return props;

    const auto roleNames = m_model->roleNames();
    const auto index = m_model->index(modelIndex, 0);
    bool hasModelData = false;

    props.reserve(roleNames.size() + 2);

    for (auto it = roleNames.constBegin(); it != roleNames.constEnd(); ++it) {
        const auto name = QString::fromUtf8(it.value());
        props.emplaceBack(name, m_model->data(index, it.key()));
        if (name == u"modelData"_s)
            hasModelData = true;
    }

    props.emplaceBack(u"index"_s, modelIndex);

    if (!hasModelData) {
        const auto role = roleNames.isEmpty() ? Qt::DisplayRole : roleNames.constBegin().key();
        props.emplaceBack(u"modelData"_s, m_model->data(index, role));
    }

    return props;
}

void LazyListView::updateDelegateData(DelegateEntry& entry) {
    if (!m_model || !entry.item)
        return;

    const auto props = delegateProperties(entry.modelIndex);
    for (const auto& [name, value] : props)
        entry.item->setProperty(name.toUtf8().constData(), value);
}

} // namespace caelestia::components
