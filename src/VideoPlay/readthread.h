#ifndef READTHREAD_H
#define READTHREAD_H

#include <QElapsedTimer>
#include <QThread>
#include <QTime>
#include <QtMultimedia>
#include <QAudioOutput>
#include "videoHead.h"

class ReadThread : public QThread
{
    Q_OBJECT
public:
    enum PlayState      // 视频播放状态
    {
        play,
        end
    };
public:
    explicit ReadThread(QObject *parent = nullptr);
  //  ~ReadThread() override;

    void initVariable();

    bool initInput();
    void setOption();
    bool setInput();
    bool setVideo();
    bool setOther();

    void transVideoPacket(AVPacket *packet);
    void decodeVideoPacket(AVPacket *packet);
    void freeResources();

    qint64 getPacketPts(AVPacket *packet);
    qint64 calcDelayTime(AVFormatContext *formatCtx, AVPacket *packet);
    void   timeDelay(AVFormatContext *formatCtx, AVPacket *packet);

    bool reconnect();

    bool hasVideoStream(){  return m_hasVideoStream;}

signals:
    void sendImage(const QImage &image);
    void sendFrame(AVFrame *frame);
    void sendPlayStart();
    void sendPlayError();
    void sendPlayFinish();
    void sendPlayPosition(int sec);

protected:
    void run() override;

public:

    void setPlayUrl(const QString &playUrl);
    void startPlay();
    void stopPlay();
    void pausePlay();
    void nextPlay();

    void snapShot();
    //录像文件保存
    void initSaveFile();
    void startSaveData(AVPacket *packet);
    void stopSaveData();
    void startSaveFile(const QString &path);
    void stopSaveFile();


private:
    volatile bool  m_isRun;
    volatile bool  m_isPause;
    volatile bool  m_isSpeed;
    volatile bool  m_isSendPosition;
    bool  m_isFirstInit;
    bool  m_isNetUrl;
    bool  m_isUsbCamera;
    bool  m_isPlayAudio;
    bool  m_audioDeviceOk;
    bool  m_switchSpeed;
    bool  m_enableFilter;
    bool  m_enableSyncList;
    int   m_lastSpeedLevel;

    QString  m_playUrl;
    int    m_frameTime;
    volatile double  m_playSpeed;
    volatile double  m_lastPlaySpeed;

    volatile bool isSave;             //开启文件保存
    bool isFirstInitSave;             //首次初始化文件保存
    bool initSaveOk;                  //初始化保存信息
    bool saveStatus;                  //开始或结束保存
    int  saveCount;                   //保存数据计数
    QString saveFileName;             //文件保存名称

    AVFormatContext *m_formatOut;
    bool m_bFirstGoP;
    // stream map.
    int  *m_pStreamMapping;
    int   m_nMappingSize;

    double  m_frameRate;
    int  m_duration;
    int  m_frameFinish;
    int  m_videoWidth;
    int  m_videoHeight;
    int  m_videoStreamIndex;

    qint64 m_startPrecessTime;
    qint64 m_pauseTime;
    qint64 m_videoFirstPts;
    qint64 m_audioFirstPts;
    uint8_t *m_videoData;
    uint8_t  *m_audioData;
    AVPacket *m_avPacket;
    AVFrame *m_videoFrame;
    AVFrame *m_videoFrameDst;
    AVFrame *m_audioFrame;
    AVFormatContext *m_avFormatContext;
    AVCodecContext *m_videoCodecCtx;
    AVCodecContext *m_audioCodecCtx;
    SwsContext *m_videoSwsCtx;
    SwrContext *m_audioSwrCtx;
    AVDictionary *m_options;
    AVCodec *m_videoDecoder;
    AVCodec *m_audioDecoder;

    QAudioOutput *m_audioOutput;
    QIODevice *m_audioDevice;

    AVFrame *m_videoFilterFrame;
    AVFilterGraph *m_filter_graph;
    AVFilterContext *m_buffersink_ctx;
    AVFilterContext *m_buffersrc_ctx;
    AVFilterInOut *m_filterOutputs;
    AVFilterInOut *m_filterInputs;

    bool m_bSnapshot;
    QString folder_name;


    bool m_hasVideoStream;
};

#endif // READTHREAD_H
