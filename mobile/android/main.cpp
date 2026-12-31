#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QVariantMap>

#ifdef Q_OS_ANDROID
#include <QJniObject>
#include <QJniEnvironment>
#include <QCoreApplication>
#endif

class PlayerBridge final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap playback MEMBER playback NOTIFY playbackChanged)
    Q_PROPERTY(QVariantMap screen MEMBER screen NOTIFY screenChanged)
public:
    QVariantMap playback;
    QVariantMap screen;
    Q_INVOKABLE void command(const QString &action, int value = 0)
    {
#ifdef Q_OS_ANDROID
        const auto activity = QNativeInterface::QAndroidApplication::context();
        if (activity.isValid())
            activity.callMethod<void>("command", action, jint(value));
#else
        Q_UNUSED(action)
        Q_UNUSED(value)
#endif
    }
    Q_INVOKABLE void catalogRequest(int token, const QString &kind, const QString &value)
    {
#ifdef Q_OS_ANDROID
        const auto activity = QNativeInterface::QAndroidApplication::context();
        if (activity.isValid())
            activity.callMethod<void>("catalogRequest", jint(token), kind, value);
#else
        Q_UNUSED(kind)
        Q_UNUSED(value)
        emit catalogReply(token, {});
#endif
    }
signals:
    void catalogReply(int token, const QString &data);
    void playbackChanged();
    void screenChanged();
    void back(int phase, float progress);
};

#ifdef Q_OS_ANDROID
// All callbacks arrive on the Android UI thread. Only the Qt event loop touches QML.
static PlayerBridge *bridge;
static void state(JNIEnv *, jclass, jint index, jboolean playing, jlong position, jlong duration,
                  jstring title, jstring artist, jstring error, jboolean liked)
{
    const QVariantMap snapshot{
        {"index", index}, {"playing", bool(playing)}, {"position", qint64(position)},
        {"duration", qint64(duration)}, {"title", QJniObject(title).toString()},
        {"artist", QJniObject(artist).toString()}, {"error", QJniObject(error).toString()},
        {"liked", bool(liked)}};
    QMetaObject::invokeMethod(bridge, [snapshot] {
        bridge->playback = snapshot;
        emit bridge->playbackChanged();
    }, Qt::QueuedConnection);
}
static void catalogReply(JNIEnv *, jclass, jint token, jstring payload)
{
    const QString data = QJniObject(payload).toString();
    QMetaObject::invokeMethod(bridge, [token, data] {
        emit bridge->catalogReply(token, data);
    }, Qt::QueuedConnection);
}
static void back(JNIEnv *, jclass, jint phase, jfloat progress)
{
    QMetaObject::invokeMethod(bridge, [=] { emit bridge->back(phase, progress); }, Qt::QueuedConnection);
}
static void insets(JNIEnv *, jclass, jfloat top, jfloat bottom, jfloat fontScale)
{
    QMetaObject::invokeMethod(bridge, [=] {
        bridge->screen = {{"top", top}, {"bottom", bottom}, {"fontScale", fontScale}};
        emit bridge->screenChanged();
    }, Qt::QueuedConnection);
}
#endif

Q_DECL_EXPORT int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    QQuickStyle::setStyle("Basic");
    PlayerBridge player;
#ifdef Q_OS_ANDROID
    bridge = &player;
    const JNINativeMethod callbacks[] = {
        {"catalogReply", "(ILjava/lang/String;)V", reinterpret_cast<void *>(catalogReply)},
        {"state", "(IZJJLjava/lang/String;Ljava/lang/String;Ljava/lang/String;Z)V", reinterpret_cast<void *>(state)},
        {"back", "(IF)V", reinterpret_cast<void *>(back)},
        {"insets", "(FFF)V", reinterpret_cast<void *>(insets)}};
    QJniEnvironment env;
    if (!env.registerNativeMethods("com/nutsty/mobile/MainActivity", callbacks, 4))
        return 1;
#endif
    QQmlApplicationEngine engine;
    engine.addImportPath("qrc:/compat");
    engine.setInitialProperties({{"bridge", QVariant::fromValue(&player)}});
    engine.load(QUrl("qrc:/mobile/android/Main.qml"));
    if (engine.rootObjects().isEmpty())
        return 1;
    player.command("ready");
    return app.exec();
}
#include "main.moc"
