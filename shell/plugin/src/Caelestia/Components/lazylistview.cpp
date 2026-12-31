#include "lazylistview.hpp"

#include <qtimer.h>

#include <algorithm>

namespace {

constexpr qreal k_fallbackHeight = 40;

QRectF clipVertical(const QRectF& rect, qreal top, qreal bottom) {
    const qreal newTop = std::max(rect.y(), top);
    const qreal newBottom = std::min(rect.y() + rect.height(), bottom);
    if (newTop >= newBottom)
        return {};
    return { rect.x(), newTop, rect.width(), newBottom - newTop };
}

} // namespace

namespace caelestia::components {

LazyListView::LazyListView(QQuickItem* parent)
    : QQuickItem(parent) {
    setFlag(ItemHasContents, false);
}

LazyListViewAttached* LazyListView::qmlAttachedProperties(QObject* object) {
    return new LazyListViewAttached(object);
}

LazyListView::~LazyListView() {
    for (auto& entry : m_delegates)
        destroyDelegate(entry);
    for (auto& entry : m_dyingDelegates)
        destroyDelegate(entry);
}

QAbstractItemModel* LazyListView::model() const {
    return m_model;
}

void LazyListView::setModel(QAbstractItemModel* model) {
    if (m_model == model)
        return;

    if (m_model)
        disconnectModel();

    m_model = model;

    if (m_model)
        connectModel();

    resetContent();
    emit modelChanged();
}

QQmlComponent* LazyListView::delegate() const {
    return m_delegate;
}

void LazyListView::setDelegate(QQmlComponent* delegate) {
    if (m_delegate == delegate)
        return;

    m_delegate = delegate;
    resetContent();
    emit delegateChanged();
}

qreal LazyListView::spacing() const {
    return m_spacing;
}

void LazyListView::setSpacing(qreal spacing) {
    if (qFuzzyCompare(m_spacing, spacing))
        return;
    m_spacing = spacing;
    emit spacingChanged();
    polish();
}

qreal LazyListView::contentHeight() const {
    return m_contentHeight;
}

qreal LazyListView::layoutHeight() const {
    return m_layoutHeight;
}

qreal LazyListView::contentY() const {
    return m_contentY;
}

void LazyListView::setContentY(qreal contentY) {
    if (qFuzzyCompare(m_contentY, contentY))
        return;
    m_contentY = contentY;
    emit contentYChanged();
    polish();
}

QRectF LazyListView::viewport() const {
    return m_viewport;
}

void LazyListView::setViewport(const QRectF& viewport) {
    if (m_viewport == viewport)
        return;
    m_viewport = viewport;
    emit viewportChanged();
    if (m_useCustomViewport)
        polish();
}

bool LazyListView::useCustomViewport() const {
    return m_useCustomViewport;
}

void LazyListView::setUseCustomViewport(bool use) {
    if (m_useCustomViewport == use)
        return;
    m_useCustomViewport = use;
    emit useCustomViewportChanged();
    polish();
}

qreal LazyListView::cacheBuffer() const {
    return m_cacheBuffer;
}

void LazyListView::setCacheBuffer(qreal buffer) {
    if (qFuzzyCompare(m_cacheBuffer, buffer))
        return;
    m_cacheBuffer = buffer;
    emit cacheBufferChanged();
    polish();
}

bool LazyListView::cullDelegates() const {
    return m_cullDelegates;
}

void LazyListView::setCullDelegates(bool cull) {
    if (m_cullDelegates == cull)
        return;
    m_cullDelegates = cull;
    emit cullDelegatesChanged();
    polish();
}

qreal LazyListView::estimatedHeight() const {
    return m_estimatedHeight;
}

void LazyListView::setEstimatedHeight(qreal height) {
    if (qFuzzyCompare(m_estimatedHeight, height))
        return;
    m_estimatedHeight = height;
    emit estimatedHeightChanged();
    polish();
}

bool LazyListView::asynchronous() const {
    return m_asynchronous;
}

void LazyListView::setAsynchronous(bool async) {
    if (m_asynchronous == async)
        return;
    m_asynchronous = async;
    emit asynchronousChanged();
}

LazyListViewAttached* LazyListView::attachedFor(QQuickItem* item) {
    return qobject_cast<LazyListViewAttached*>(qmlAttachedPropertiesObject<LazyListView>(item, false));
}

LazyListViewAttached* LazyListView::attachedForCreate(QQuickItem* item) {
    return qobject_cast<LazyListViewAttached*>(qmlAttachedPropertiesObject<LazyListView>(item, true));
}

qreal LazyListView::effectiveEstimatedHeight() const {
    if (m_estimatedHeight >= 0)
        return m_estimatedHeight;
    if (m_knownHeightCount > 0)
        return m_knownHeightSum / m_knownHeightCount;
    return k_fallbackHeight;
}

qreal LazyListView::layoutHeightAt(int index) const {
    const auto& record = m_layout[index];
    return record.heightKnown ? record.height : effectiveEstimatedHeight();
}

qreal LazyListView::visibleHeightAt(int index) const {
    const auto it = m_delegates.find(index);
    if (it != m_delegates.end() && it->item)
        return delegateVisibleHeight(it->item);
    return layoutHeightAt(index);
}

qreal LazyListView::visualYAt(int index) const {
    qreal y = 0;
    bool hasItem = false;
    for (int i = 0; i < index; ++i) {
        const qreal h = visibleHeightAt(i);
        if (h <= 0)
            continue;
        if (hasItem)
            y += m_spacing;
        hasItem = true;
        y += h;
    }
    if (hasItem && visibleHeightAt(index) > 0)
        y += m_spacing;
    return y;
}

qreal LazyListView::viewportTop() const {
    return m_useCustomViewport ? m_viewport.y() : m_contentY;
}

void LazyListView::trackHeight(qreal height) {
    m_knownHeightSum += height;
    ++m_knownHeightCount;
}

void LazyListView::untrackHeight(qreal height) {
    m_knownHeightSum -= height;
    --m_knownHeightCount;
}

LazyListView::HeightUpdate LazyListView::setKnownHeight(int index, qreal height) {
    auto& record = m_layout[index];
    const HeightUpdate previous{ .previousHeight = layoutHeightAt(index), .wasKnown = record.heightKnown };

    if (record.heightKnown)
        untrackHeight(record.height);
    record.height = height;
    record.heightKnown = true;
    trackHeight(height);

    return previous;
}

void LazyListView::adjustViewportIfAbove(int index, QQuickItem* item, qreal delta) {
    auto* attached = attachedFor(item);
    if (attached && attached->trackViewport() && m_layout[index].targetY < viewportTop())
        emit viewportAdjustNeeded(delta);
}

qreal LazyListView::delegateHeight(QQuickItem* item) {
    if (!item)
        return 0;

    auto* attached = attachedFor(item);
    if (attached && attached->preferredHeight() >= 0)
        return attached->preferredHeight();

    return item->implicitHeight();
}

qreal LazyListView::delegateVisibleHeight(QQuickItem* item) {
    if (!item)
        return 0;

    auto* attached = attachedFor(item);
    if (attached && attached->visibleHeight() >= 0)
        return attached->visibleHeight();

    return delegateHeight(item);
}

bool LazyListView::isDelegateReady(QQuickItem* item) {
    if (!item)
        return false;
    auto* attached = attachedFor(item);
    return !attached || attached->ready();
}

int LazyListView::removeDuration() const {
    return m_removeDuration;
}

void LazyListView::setRemoveDuration(int duration) {
    if (m_removeDuration == duration)
        return;
    m_removeDuration = duration;
    emit removeDurationChanged();
}

int LazyListView::readyDelay() const {
    return m_readyDelay;
}

void LazyListView::setReadyDelay(int delay) {
    if (m_readyDelay == delay)
        return;
    m_readyDelay = delay;
    emit readyDelayChanged();
}

int LazyListView::count() const {
    return m_model ? m_model->rowCount() : 0;
}

QQuickItem* LazyListView::itemAtIndex(int index) const {
    return m_delegates.value(index).item;
}

QQuickItem* LazyListView::itemAt(qreal x, qreal y) const {
    if (x < 0 || x >= width() || y < 0)
        return nullptr;

    const auto children = childItems();
    for (auto* const item : children | std::views::reverse) {
        if (!m_itemToIndex.contains(item) || !item->isVisible())
            continue;

        const auto top = item->y() + m_contentY;
        const auto bottom = top + delegateVisibleHeight(item);

        if (y >= top && y < bottom)
            return item;
    }

    return nullptr;
}

void LazyListView::componentComplete() {
    QQuickItem::componentComplete();
    m_componentComplete = true;
    resetContent();
}

void LazyListView::geometryChange(const QRectF& newGeometry, const QRectF& oldGeometry) {
    QQuickItem::geometryChange(newGeometry, oldGeometry);

    if (!m_componentComplete)
        return;

    if (!qFuzzyCompare(newGeometry.width(), oldGeometry.width())) {
        for (auto& entry : m_delegates) {
            if (entry.item)
                entry.item->setWidth(newGeometry.width());
        }
    }

    polish();
}

void LazyListView::updatePolish() {
    if (!m_componentComplete || !m_model || !m_delegate)
        return;

    flushPendingInserts();
    relayout();
    syncDelegates();

    for (auto& record : m_layout)
        record.isNew = false;

    positionDelegates();
}

void LazyListView::flushPendingInserts() {
    for (auto& entry : m_delegates) {
        if (!entry.pendingInsert || !entry.item)
            continue;

        if (m_readyDelay <= 0) {
            entry.pendingInsert = false;
            revealDelegate(entry.item);
            continue;
        }

        if (!entry.readyDelayStarted) {
            entry.readyDelayStarted = true;
            QTimer::singleShot(m_readyDelay, this, [this, item = entry.item] {
                finishDelayedInsert(item);
            });
        }
    }
}

void LazyListView::revealDelegate(QQuickItem* item) {
    item->setVisible(true);

    auto* attached = attachedFor(item);
    if (attached) {
        attached->setAdding(false);
        attached->setReady(true);
    }
}

void LazyListView::finishDelayedInsert(QQuickItem* item) {
    const int idx = indexOfDelegate(item);
    if (idx < 0)
        return;

    auto& entry = m_delegates[idx];
    if (!entry.pendingInsert)
        return;

    entry.pendingInsert = false;
    entry.readyDelayStarted = false;

    if (idx < static_cast<int>(m_layout.size()))
        item->setY(visualYAt(idx) - m_contentY);

    revealDelegate(item);

    if (idx < static_cast<int>(m_layout.size())) {
        item->setProperty("y", m_layout[idx].targetY - m_contentY);
        updateLayoutY(item, idx);
    }

    polish();
}

void LazyListView::positionDelegates() {
    for (auto& entry : m_delegates) {
        if (!entry.item || entry.pendingRemoval || entry.pendingInsert)
            continue;

        const int idx = entry.modelIndex;
        if (idx < 0 || idx >= static_cast<int>(m_layout.size()))
            continue;

        if (m_layout[idx].heightKnown && qFuzzyIsNull(m_layout[idx].height))
            continue;

        entry.item->setProperty("y", m_layout[idx].targetY - m_contentY);
        updateLayoutY(entry.item, idx);
    }
}

void LazyListView::updateLayoutY(QQuickItem* item, int index) {
    auto* attached = attachedFor(item);
    if (attached)
        attached->setLayoutY(m_layout[index].targetY - m_contentY);
}

void LazyListView::relayout() {
    updateLayoutPositions();
    updateContentHeight();
}

void LazyListView::updateLayoutPositions() {
    qreal y = 0;
    bool hasItem = false;
    for (int i = 0; i < static_cast<int>(m_layout.size()); ++i) {
        auto& record = m_layout[i];
        record.targetY = y;

        const qreal h = layoutHeightAt(i);
        if (h <= 0)
            continue;

        if (hasItem) {
            y += m_spacing;
            record.targetY = y;
        }
        hasItem = true;
        y += h;
    }

    if (!qFuzzyCompare(m_layoutHeight + 1.0, y + 1.0)) {
        m_layoutHeight = y;
        emit layoutHeightChanged();
    }
}

void LazyListView::updateContentHeight() {
    const int last = static_cast<int>(m_layout.size()) - 1;
    qreal visY = last < 0 ? 0 : visualYAt(last) + visibleHeightAt(last);

    for (const auto& dying : std::as_const(m_dyingDelegates)) {
        if (!dying.item)
            continue;
        const qreal dyingH = delegateVisibleHeight(dying.item);
        if (dyingH > 0)
            visY = std::max(visY, dying.item->y() + dyingH);
    }

    if (!qFuzzyCompare(m_contentHeight + 1.0, visY + 1.0)) {
        m_contentHeight = visY;
        emit contentHeightChanged();
    }
}

void LazyListView::scheduleRelayout() {
    if (m_relayoutPending)
        return;

    m_relayoutPending = true;
    QTimer::singleShot(0, this, [this] {
        m_relayoutPending = false;
        relayout();
        polish();
    });
}

QRectF LazyListView::effectiveViewport() const {
    QRectF vp;
    if (m_useCustomViewport)
        vp = m_viewport;
    else
        vp = QRectF(0, m_contentY, width(), height());

    if (!m_useCustomViewport && m_layoutHeight > 0) {
        const qreal top = std::min(vp.y(), m_layoutHeight);
        const qreal bottom = std::max(vp.y() + vp.height(), 0.0);
        if (bottom > top)
            vp = QRectF(vp.x(), top, vp.width(), bottom - top);
    }

    vp.adjust(0, -m_cacheBuffer, 0, m_cacheBuffer);

    if (m_layoutHeight > 0)
        return clipVertical(vp, 0, m_layoutHeight);

    return vp;
}

std::pair<int, int> LazyListView::computeVisibleRange() const {
    if (m_layout.isEmpty())
        return { -1, -1 };

    if (!m_cullDelegates)
        return { 0, static_cast<int>(m_layout.size()) - 1 };

    const auto vp = effectiveViewport();
    if (vp.isEmpty())
        return { -1, -1 };

    const qreal vpTop = vp.y();
    const qreal vpBottom = vp.y() + vp.height();

    int lo = 0;
    int hi = static_cast<int>(m_layout.size()) - 1;
    int first = static_cast<int>(m_layout.size());

    while (lo <= hi) {
        const int mid = lo + (hi - lo) / 2;
        const auto& record = m_layout[mid];
        const qreal itemBottom = record.targetY + (record.heightKnown ? record.height : effectiveEstimatedHeight());

        if (itemBottom >= vpTop) {
            first = mid;
            hi = mid - 1;
        } else {
            lo = mid + 1;
        }
    }

    if (first >= static_cast<int>(m_layout.size()))
        return { -1, -1 };

    int last = first;
    for (int i = first; i < static_cast<int>(m_layout.size()); ++i) {
        if (m_layout[i].targetY > vpBottom)
            break;
        last = i;
    }

    return { first, last };
}

} // namespace caelestia::components
