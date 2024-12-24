#ifndef DISPLAYVIDEO_H
#define DISPLAYVIDEO_H

#include <QQuickPaintedItem>
#include <QImage>
#include "readthread.h"
#include <QUdpSocket>
#include <QSharedPointer>
#include <QQuickItem>
#include <QQuickItemGrabResult>
#include <QQuickWindow>

#pragma pack(push,1)
typedef struct _ControlData
{
    uint8_t frame;    //0xFF
    uint32_t target_x;
    uint32_t target_y;
} ControlData;
#pragma   pack(pop)

class DisplayVideo : public QQuickPaintedItem
{
    Q_OBJECT
public:
    DisplayVideo();
    ~ DisplayVideo();


    enum PlayStatus
    {
        Play_Default = 0,
        Play_Start,
        Play_Error,
        Play_Finish
    };

    Q_PROPERTY(QString playUrl READ playUrl NOTIFY playUrlChanged)

    QString playUrl() {return m_playUrl;}

    static void initFFmpegLib();
    //状态初始化
    void initState();
    //播放控制接口
    Q_INVOKABLE  void setPlayUrl(const QString &url);
    Q_INVOKABLE  void open();
    Q_INVOKABLE  void close();
    Q_INVOKABLE  void pause();
    Q_INVOKABLE  void next();
    Q_INVOKABLE  void clear();
    void msSleep(int msec);

    Q_INVOKABLE void saveAddresses(const QStringList &addresses);
    Q_INVOKABLE QStringList loadAddresses();
signals:
    void sendPlayStart();             //可再向上层转发信号
    void sendPlayError();
    void sendPlayFinish();
    void sendPlayPosition(int sec);
    void playUrlChanged(QString url);

     void waitProgress();

public slots:
    void updateImage(const QImage &image);
    void threadPlayStart();
    void threadPlayError();
    void threadPlayFinish();
    void threadPlayPosition(int sec);

protected:
    virtual void paint(QPainter *paint);

private:
    QImage image;
    int playStatus;    //0默认 1播放 2失败 3结束

    ReadThread* m_readThread = nullptr;
    QUdpSocket *udpSendControlSocket;
    ControlData controlData;
    QString strVideoPath;
    int target_x;
    int target_y;

    QString m_playUrl;

public:

    Q_PROPERTY(QString  strVideoPath   READ getStrVideoPath  WRITE setStrVideoPath NOTIFY strVideoPathChanged)
    Q_INVOKABLE  void snapshot();
    Q_INVOKABLE void startSaveFile(const QString &path);
    Q_INVOKABLE void stopSaveFile();
    //send data
    Q_INVOKABLE void        sendScreenPoint(int x,int y);
    QStringList getUrlIp(const QString & strText);
    void        sendUdpData(const ControlData &data);
    QString     getStrVideoPath() const{return strVideoPath;}
    void        setStrVideoPath(const QString &value);

    bool hasVideo() {return m_readThread->hasVideoStream();}
signals:
    void strVideoPathChanged(QString strPath);
};

#endif // DISPLAYVIDEO_H
