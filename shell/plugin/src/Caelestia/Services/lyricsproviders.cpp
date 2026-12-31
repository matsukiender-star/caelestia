// Where the lyrics come from: local files, LRCLIB and NetEase.
#include <qjsonarray.h>
#include <qnetworkcookiejar.h>
#include <qtimer.h>
#include <qurlquery.h>

#include <utility>

#include "lyrics.hpp"
#include "lyricslogging.hpp"
#include "lyricsmatching.hpp"

namespace caelestia::services {

using Qt::StringLiterals::operator""_s;
using Qt::StringLiterals::operator""_ba;

namespace {

constexpr int kTransferTimeoutMs = 10000;

[[nodiscard]] const QHash<QByteArray, QByteArray>& netEaseHeaders() {
    static const QHash<QByteArray, QByteArray> h = {
        { "User-Agent"_ba, "Mozilla/5.0 (X11; Linux x86_64; rv:120.0) Gecko/20100101 Firefox/120.0"_ba },
        { "Referer"_ba, "https://music.163.com/"_ba },
    };
    return h;
}

[[nodiscard]] const QHash<QByteArray, QByteArray>& lrclibHeaders() {
    static const QHash<QByteArray, QByteArray> h = {
        { "User-Agent"_ba, "caelestia-shell (https://github.com/caelestia-kde/caelestia)"_ba },
    };
    return h;
}

} // namespace

void Lyrics::candidateFailed(int reqId) {
    if (reqId != m_currentRequestId)
        return;
    if (m_restoringCandidate) {
        m_restoringCandidate = false;
        m_selected = {};
        emit selectedCandidateChanged();
        tryPreferred(reqId);
    } else {
        chainNext(m_backend, reqId);
    }
}

bool Lyrics::retryRequest(QNetworkReply* reply, int reqId, std::function<void()> retry) {
    const auto error = reply->error();
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const bool temporary = error == QNetworkReply::TimeoutError ||
                           error == QNetworkReply::TemporaryNetworkFailureError ||
                           error == QNetworkReply::RemoteHostClosedError || status == 429 || status >= 500;
    if (reqId != m_currentRequestId || !temporary || m_retries.value(reply->url()) >= 1)
        return false;
    ++m_retries[reply->url()];
    QTimer::singleShot(750, this, [this, reqId, retry = std::move(retry)] {
        if (reqId == m_currentRequestId)
            retry();
    });
    return true;
}

void Lyrics::tryPreferred(int reqId) {
    switch (m_preferredBackend) {
    case LyricsBackend::Local:
        tryLocal(reqId);
        break;
    case LyricsBackend::LRCLIB:
        tryLrclib(reqId);
        break;
    case LyricsBackend::NetEase:
        tryNetEase(reqId);
        break;
    case LyricsBackend::Auto:
    default:
        tryLocal(reqId);
        break;
    }
}

void Lyrics::chainNext(LyricsBackend::Backend just_failed, int reqId) {
    if (m_preferredBackend != LyricsBackend::Auto) {
        setLoading(false);
        return;
    }
    switch (just_failed) {
    case LyricsBackend::Local:
        tryLrclib(reqId);
        return;
    case LyricsBackend::LRCLIB:
        tryNetEase(reqId);
        return;
    case LyricsBackend::NetEase:
    default:
        setLoading(false);
        return;
    }
}

void Lyrics::tryLocal(int reqId) {
    if (reqId != m_currentRequestId) {
        return;
    }

    setBackend(LyricsBackend::Local);

    const QString dir = lyricsDir();
    if (dir.isEmpty()) {
        chainNext(LyricsBackend::Local, reqId);
        return;
    }

    const QString direct = tryReadLocalLrc(dir, m_artist, m_title);
    if (!direct.isEmpty()) {
        QFile f(direct);
        if (f.open(QIODevice::ReadOnly)) {
            const QString text = QString::fromUtf8(f.readAll());
            const auto lines = parseLrc(text);
            if (!lines.isEmpty()) {
                setLines(lines, LyricsBackend::Local);
                appendCandidates(
                    { LyricCandidate(LyricsBackend::Local, direct, m_title, m_artist, m_album, m_duration) });
                m_selected = LyricCandidate(LyricsBackend::Local, direct, m_title, m_artist, m_album, m_duration);
                emit selectedCandidateChanged();
                if (!m_settingFromPrefs) {
                    persistTrackPrefs();
                }
                setLoading(false);
                return;
            }
        }
    }

    const QString recursive = findLocalLrcRecursive(dir, m_artist, m_title);
    if (!recursive.isEmpty()) {
        QFile f(recursive);
        if (f.open(QIODevice::ReadOnly)) {
            const QString text = QString::fromUtf8(f.readAll());
            const auto lines = parseLrc(text);
            if (!lines.isEmpty()) {
                setLines(lines, LyricsBackend::Local);
                appendCandidates(
                    { LyricCandidate(LyricsBackend::Local, recursive, m_title, m_artist, m_album, m_duration) });
                m_selected = LyricCandidate(LyricsBackend::Local, recursive, m_title, m_artist, m_album, m_duration);
                emit selectedCandidateChanged();
                if (!m_settingFromPrefs) {
                    persistTrackPrefs();
                }
                setLoading(false);
                return;
            }
        }
    }

    qCDebug(lcLyrics) << "no local lrc for" << m_artist << "-" << m_title;
    chainNext(LyricsBackend::Local, reqId);
}

void Lyrics::tryLrclib(int reqId) {
    if (reqId != m_currentRequestId) {
        return;
    }

    setBackend(LyricsBackend::LRCLIB);

    QUrl url(u"https://lrclib.net/api/get"_s);
    QUrlQuery q;
    q.addQueryItem(u"track_name"_s, m_title);
    q.addQueryItem(u"artist_name"_s, m_artist);
    if (!m_album.isEmpty()) {
        q.addQueryItem(u"album_name"_s, m_album);
    }
    if (m_duration > 0) {
        q.addQueryItem(u"duration"_s, QString::number(qRound(m_duration)));
    }
    url.setQuery(q);

    auto* reply = getJson(url, lrclibHeaders());
    trackReply(reqId, reply);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, reqId] {
        reply->deleteLater();
        if (reqId != m_currentRequestId) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            if (retryRequest(reply, reqId, [this, reqId] {
                    tryLrclib(reqId);
                }))
                return;
            qCDebug(lcLyrics) << "lrclib /get error:" << reply->errorString();
            searchLrclibCandidates(reqId, true);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonObject obj = doc.object();
        const QString synced = obj.value(u"syncedLyrics"_s).toString();
        const qint64 id = static_cast<qint64>(obj.value(u"id"_s).toDouble());

        if (synced.isEmpty()) {
            qCDebug(lcLyrics) << "lrclib: no syncedLyrics for" << m_artist << "-" << m_title;
            searchLrclibCandidates(reqId, true);
            return;
        }

        const auto lines = parseLrc(synced);
        if (lines.isEmpty()) {
            searchLrclibCandidates(reqId, true);
            return;
        }

        writeCachedLrc(LyricsBackend::LRCLIB, QString::number(id), synced);
        setLines(lines, LyricsBackend::LRCLIB);
        const LyricCandidate cand(LyricsBackend::LRCLIB, QString::number(id), obj.value(u"trackName"_s).toString(),
            obj.value(u"artistName"_s).toString(), obj.value(u"albumName"_s).toString(),
            obj.value(u"duration"_s).toDouble());
        appendCandidates({ cand });
        m_selected = cand;
        emit selectedCandidateChanged();
        if (!m_settingFromPrefs) {
            persistTrackPrefs();
        }
        setLoading(false);
    });
}

void Lyrics::tryNetEase(int reqId) {
    if (reqId != m_currentRequestId) {
        return;
    }

    setBackend(LyricsBackend::NetEase);

    m_nam->setCookieJar(new QNetworkCookieJar(m_nam));

    QUrl url(u"https://music.163.com/api/search/get"_s);
    QUrlQuery q;
    q.addQueryItem(u"s"_s, u"%1 %2"_s.arg(lyricsmatching::title(m_title), lyricsmatching::artist(m_artist)));
    q.addQueryItem(u"type"_s, u"1"_s);
    q.addQueryItem(u"limit"_s, u"5"_s);
    url.setQuery(q);

    auto* reply = getJson(url, netEaseHeaders());
    trackReply(reqId, reply);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, reqId] {
        reply->deleteLater();
        if (reqId != m_currentRequestId) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            if (retryRequest(reply, reqId, [this, reqId] {
                    tryNetEase(reqId);
                }))
                return;
            qCDebug(lcLyrics) << "netease /search error:" << reply->errorString();
            chainNext(LyricsBackend::NetEase, reqId);
            return;
        }

        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonArray songs = doc.object().value(u"result"_s).toObject().value(u"songs"_s).toArray();

        qint64 bestId = -1;
        double bestScore = -1;
        LyricCandidate bestCandidate;
        for (const auto& v : songs) {
            const QJsonObject song = v.toObject();
            QStringList artists;
            for (const auto& artist : song.value(u"artists"_s).toArray())
                artists.append(artist.toObject().value(u"name"_s).toString());
            const QString candidateArtist = artists.join(u", "_s);
            const QString candidateTitle = song.value(u"name"_s).toString();
            const double duration = song.value(u"duration"_s).toDouble() / 1000.0;
            const double score =
                lyricsmatching::score(m_title, m_artist, m_duration, candidateTitle, candidateArtist, duration);
            if (score > bestScore) {
                bestScore = score;
                bestId = static_cast<qint64>(song.value(u"id"_s).toDouble());
                bestCandidate = LyricCandidate(LyricsBackend::NetEase, QString::number(bestId), candidateTitle,
                    candidateArtist, song.value(u"album"_s).toObject().value(u"name"_s).toString(), duration);
            }
        }

        if (bestId < 0) {
            qCDebug(lcLyrics) << "netease: no artist match for" << m_artist << "-" << m_title;
            chainNext(LyricsBackend::NetEase, reqId);
            return;
        }

        m_selected = bestCandidate;
        emit selectedCandidateChanged();
        fetchNetEaseLyricsById(QString::number(bestId), reqId);
    });
}

void Lyrics::searchLrclibCandidates(int reqId, bool fallback) {
    QUrl url(u"https://lrclib.net/api/search"_s);
    QUrlQuery q;
    q.addQueryItem(u"track_name"_s, lyricsmatching::title(m_title));
    q.addQueryItem(u"artist_name"_s, lyricsmatching::artist(m_artist));
    url.setQuery(q);

    auto* reply = getJson(url, lrclibHeaders());
    trackReply(reqId, reply);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, reqId, fallback] {
        reply->deleteLater();
        if (reqId != m_currentRequestId) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            if (fallback && retryRequest(reply, reqId, [this, reqId] {
                    searchLrclibCandidates(reqId, true);
                }))
                return;
            qCDebug(lcLyrics) << "lrclib /search error:" << reply->errorString();
            if (fallback)
                chainNext(LyricsBackend::LRCLIB, reqId);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonArray arr = doc.array();

        QList<LyricCandidate> add;
        QJsonObject best;
        double bestScore = -1;
        add.reserve(arr.size());
        for (const auto& v : arr) {
            const QJsonObject o = v.toObject();
            if (o.value(u"syncedLyrics"_s).isNull() && o.value(u"plainLyrics"_s).isNull()) {
                continue;
            }
            if (!o.value(u"syncedLyrics"_s).toString().isEmpty()) {
                const double score =
                    lyricsmatching::score(m_title, m_artist, m_duration, o.value(u"trackName"_s).toString(),
                        o.value(u"artistName"_s).toString(), o.value(u"duration"_s).toDouble());
                if (score > bestScore) {
                    bestScore = score;
                    best = o;
                }
            }
            add.append(
                LyricCandidate(LyricsBackend::LRCLIB, QString::number(static_cast<qint64>(o.value(u"id"_s).toDouble())),
                    o.value(u"trackName"_s).toString(), o.value(u"artistName"_s).toString(),
                    o.value(u"albumName"_s).toString(), o.value(u"duration"_s).toDouble()));
        }
        appendCandidates(add);
        if (fallback) {
            const QString text = best.value(u"syncedLyrics"_s).toString();
            const auto lines = parseLrc(text);
            if (bestScore < 0 || lines.isEmpty()) {
                chainNext(LyricsBackend::LRCLIB, reqId);
                return;
            }
            const QString id = QString::number(static_cast<qint64>(best.value(u"id"_s).toDouble()));
            writeCachedLrc(LyricsBackend::LRCLIB, id, text);
            m_selected = LyricCandidate(LyricsBackend::LRCLIB, id, best.value(u"trackName"_s).toString(),
                best.value(u"artistName"_s).toString(), best.value(u"albumName"_s).toString(),
                best.value(u"duration"_s).toDouble());
            emit selectedCandidateChanged();
            setLines(lines, LyricsBackend::LRCLIB);
            persistTrackPrefs();
            setLoading(false);
        }
    });
}

void Lyrics::searchNetEaseCandidates(int reqId) {
    m_nam->setCookieJar(new QNetworkCookieJar(m_nam));

    QUrl url(u"https://music.163.com/api/search/get"_s);
    QUrlQuery q;
    q.addQueryItem(u"s"_s, u"%1 %2"_s.arg(lyricsmatching::title(m_title), lyricsmatching::artist(m_artist)));
    q.addQueryItem(u"type"_s, u"1"_s);
    q.addQueryItem(u"limit"_s, u"5"_s);
    url.setQuery(q);

    auto* reply = getJson(url, netEaseHeaders());
    trackReply(reqId, reply);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, reqId] {
        reply->deleteLater();
        if (reqId != m_currentRequestId) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            qCDebug(lcLyrics) << "netease candidates error:" << reply->errorString();
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QJsonArray songs = doc.object().value(u"result"_s).toObject().value(u"songs"_s).toArray();

        QList<LyricCandidate> add;
        add.reserve(songs.size());
        for (const auto& v : songs) {
            const QJsonObject s = v.toObject();
            QStringList artistNames;
            const QJsonArray artists = s.value(u"artists"_s).toArray();
            artistNames.reserve(artists.size());
            for (const auto& a : artists) {
                artistNames.append(a.toObject().value(u"name"_s).toString());
            }
            add.append(LyricCandidate(LyricsBackend::NetEase,
                QString::number(static_cast<qint64>(s.value(u"id"_s).toDouble())), s.value(u"name"_s).toString(),
                artistNames.join(u", "_s)));
        }
        appendCandidates(add);
    });
}

void Lyrics::fetchLrclibById(const QString& id, int reqId) {
    QUrl url(u"https://lrclib.net/api/get/"_s + id);
    auto* reply = getJson(url, lrclibHeaders());
    trackReply(reqId, reply);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, reqId, id] {
        reply->deleteLater();
        if (reqId != m_currentRequestId) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            if (retryRequest(reply, reqId, [this, reqId, id] {
                    fetchLrclibById(id, reqId);
                }))
                return;
            qCWarning(lcLyrics) << "lrclib /get/{id} error:" << reply->errorString();
            candidateFailed(reqId);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QString synced = doc.object().value(u"syncedLyrics"_s).toString();
        if (synced.isEmpty()) {
            qCDebug(lcLyrics) << "lrclib /get/{id}: no syncedLyrics";
            candidateFailed(reqId);
            return;
        }
        writeCachedLrc(LyricsBackend::LRCLIB, id, synced);
        setLines(parseLrc(synced), LyricsBackend::LRCLIB);
        if (!m_hasLyrics)
            candidateFailed(reqId);
        else
            setLoading(false);
    });
}

void Lyrics::fetchNetEaseLyricsById(const QString& id, int reqId) {
    QUrl url(u"https://music.163.com/api/song/lyric"_s);
    QUrlQuery q;
    q.addQueryItem(u"id"_s, id);
    q.addQueryItem(u"lv"_s, u"1"_s);
    q.addQueryItem(u"kv"_s, u"1"_s);
    q.addQueryItem(u"tv"_s, u"-1"_s);
    url.setQuery(q);

    auto* reply = getJson(url, netEaseHeaders());
    trackReply(reqId, reply);

    QObject::connect(reply, &QNetworkReply::finished, this, [this, reply, reqId, id] {
        reply->deleteLater();
        if (reqId != m_currentRequestId) {
            return;
        }
        if (reply->error() != QNetworkReply::NoError) {
            if (retryRequest(reply, reqId, [this, reqId, id] {
                    fetchNetEaseLyricsById(id, reqId);
                }))
                return;
            qCWarning(lcLyrics) << "netease /lyric error:" << reply->errorString();
            candidateFailed(reqId);
            return;
        }
        const QJsonDocument doc = QJsonDocument::fromJson(reply->readAll());
        const QString lrc = doc.object().value(u"lrc"_s).toObject().value(u"lyric"_s).toString();
        if (lrc.isEmpty()) {
            qCDebug(lcLyrics) << "netease /lyric: empty for id" << id;
            candidateFailed(reqId);
            return;
        }
        const auto lines = parseLrc(lrc);
        if (lines.isEmpty()) {
            candidateFailed(reqId);
            return;
        }
        writeCachedLrc(LyricsBackend::NetEase, id, lrc);
        setLines(lines, LyricsBackend::NetEase);
        persistTrackPrefs();
        setLoading(false);
    });
}

QNetworkReply* Lyrics::getJson(const QUrl& url, const QHash<QByteArray, QByteArray>& headers) {
    QNetworkRequest req(url);
    req.setAttribute(QNetworkRequest::CacheLoadControlAttribute, QNetworkRequest::AlwaysNetwork);
    req.setTransferTimeout(kTransferTimeoutMs);
    req.setRawHeader("Cache-Control"_ba, "no-cache, no-store"_ba);
    req.setRawHeader("Pragma"_ba, "no-cache"_ba);
    req.setRawHeader("Connection"_ba, "close"_ba);
    req.setRawHeader("Accept"_ba, "application/json"_ba);
    for (auto it = headers.constBegin(); it != headers.constEnd(); ++it) {
        req.setRawHeader(it.key(), it.value());
    }
    return m_nam->get(req);
}

} // namespace caelestia::services
