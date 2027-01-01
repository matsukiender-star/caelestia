// SPDX-License-Identifier: GPL-3.0-only
#include <qsignalspy.h>
#include <qsgnode.h>
#include <qtest.h>

#include "visualiserbars.hpp"

using caelestia::components::VisualiserBars;

namespace {

class VisualiserBarsTest : public QObject {
    Q_OBJECT

private slots:
    static void advancesAndEmitsSettledOnce();
    static void settlesImmediatelyWhenDurationIsNonPositive();
    static void clearsSettledStateOnEmptyValues();
    static void neverHandsOutAnEmptyNode();
};

void VisualiserBarsTest::advancesAndEmitsSettledOnce() {
    VisualiserBars bars;
    bars.setAnimationDuration(180);
    const QSignalSpy settledSpy(&bars, &VisualiserBars::settledChanged);

    bars.setValues({ 0.25, 0.75, 1.0 });
    QVERIFY(!bars.settled());
    QCOMPARE(settledSpy.size(), 1);

    for (int i = 0; i < 40; ++i)
        bars.advance(0.05);

    QVERIFY(bars.settled());
    QCOMPARE(settledSpy.size(), 2);

    bars.advance(0.05);
    QCOMPARE(settledSpy.size(), 2);
}

void VisualiserBarsTest::settlesImmediatelyWhenDurationIsNonPositive() {
    VisualiserBars bars;
    bars.setAnimationDuration(0);
    const QSignalSpy settledSpy(&bars, &VisualiserBars::settledChanged);

    bars.setValues({ 0.5, 0.9 });
    QVERIFY(!bars.settled());

    bars.advance(0.016);
    QVERIFY(bars.settled());
    QCOMPARE(settledSpy.size(), 2);
}

void VisualiserBarsTest::clearsSettledStateOnEmptyValues() {
    VisualiserBars bars;
    const QSignalSpy settledSpy(&bars, &VisualiserBars::settledChanged);

    bars.setValues({ 0.4, 0.8 });
    QVERIFY(!bars.settled());

    bars.setValues({});
    QVERIFY(bars.settled());
    QCOMPARE(settledSpy.size(), 2);
}

void VisualiserBarsTest::neverHandsOutAnEmptyNode() {
    class Bars : public VisualiserBars {
    public:
        using VisualiserBars::updatePaintNode;
    } bars;
    bars.setSize(QSizeF(400, 100));
    bars.setValues({ 0.5, 0.9 });
    QVERIFY(!bars.updatePaintNode(nullptr, nullptr));

    bars.advance(0.05);
    QSGNode* node = bars.updatePaintNode(nullptr, nullptr);
    QVERIFY(node);
    QVERIFY(static_cast<QSGGeometryNode*>(node)->geometry()->vertexCount() > 0);
    QCOMPARE(bars.updatePaintNode(node, nullptr), node);

    bars.setAnimationDuration(0);
    bars.setValues({ 0.0, 0.0 });
    bars.advance(0.05);
    QVERIFY(!bars.updatePaintNode(node, nullptr));
}

} // namespace

QTEST_MAIN(VisualiserBarsTest)
#include "visualiserbars-test.moc"
