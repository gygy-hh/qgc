#include "readthread.h"
#include <QEventLoop>
#include <QTimer>
#include <QDebug>
#include <qimage.h>
#include <QDir>
ReadThread::ReadThread(QObject *parent)
    : QThread{parent}
{
    initVariable();
}

void ReadThread::initVariable()
{
    m_isRun = false;
    m_isFirstInit = false;
    m_isPause = false;
    m_isSpeed = false;
    m_isSendPosition = true;
    m_enableFilter = false;
    m_isPlayAudio = true;
    m_audioDeviceOk = false;
    m_enableSyncList = false;
    m_frameFinish = 0;
    m_videoWidth = 0;
    m_videoHeight = 0;
    m_videoStreamIndex = -1;

    m_videoData = nullptr;
    m_audioData = nullptr;
    m_avPacket = nullptr;
    m_videoFrame = nullptr;
    m_videoFrameDst = nullptr;
    m_audioFrame = nullptr;
    m_avFormatContext = nullptr;
    m_videoCodecCtx = nullptr;
    m_audioCodecCtx = nullptr;
    m_videoSwsCtx = nullptr;
    m_audioSwrCtx = nullptr;
    m_options = nullptr;
    m_videoDecoder = nullptr;
    m_audioDecoder = nullptr;
    m_audioOutput = nullptr;
    m_audioDevice = nullptr;
    m_formatOut = nullptr;

    m_videoFilterFrame = nullptr;
    m_filterInputs = nullptr;
    m_filterOutputs = nullptr;
    m_filter_graph = nullptr;
    m_buffersrc_ctx = nullptr;
    m_buffersink_ctx = nullptr;
    m_bSnapshot = false;


    folder_name= "snashotImages";

    QDir dir(QDir::currentPath());


    if(!dir.exists(folder_name))
    {
        dir.mkdir(folder_name);
    }

    m_hasVideoStream = false;
    m_nMappingSize = 0;
    m_pStreamMapping = nullptr;
}

bool ReadThread::initInput()
{
    //初始化参数
    setOption();
    //初始化输入
    if (!setInput())
    {
        return false;
    }
    //初始化视频
    if (!setVideo())
    {
        return false;
    }

    if (!setOther())
    {
        return false;
    }
    return true;
}

void ReadThread::setOption()
{
    //设置缓存大小,1080p可将值调大
    av_dict_set(&m_options, "buffer_size", "8192000", 0);
    //以tcp方式打开,如果以udp方式打开将tcp替换为udp
    av_dict_set(&m_options, "rtsp_transport", "tcp", 0);
    //设置超时断开连接时间,单位微秒,3000000表示3秒
    av_dict_set(&m_options, "stimeout", "3000000", 0);
    //设置最大时延,单位微秒,1000000表示1秒
    av_dict_set(&m_options, "max_delay", "5000000", 0);
    //自动开启线程数
    av_dict_set(&m_options, "threads", "auto", 0);
}

bool ReadThread::setInput()
{
    m_avFormatContext = avformat_alloc_context();

    AVInputFormat *iFmt = NULL;
    if(m_isUsbCamera)
    {
        iFmt = av_find_input_format("dshow");
    }

    int result = avformat_open_input(&m_avFormatContext, m_playUrl.toStdString().data(), iFmt, &m_options);
    if (result < 0)
    {
        qDebug() << "open input error" << m_playUrl;
        return false;
    }

    //获取流信息
    result = avformat_find_stream_info(m_avFormatContext, nullptr);
    if (result < 0)
    {
        qDebug() <<"find stream info error";
        return false;
    }

    return true;
}

bool ReadThread::setVideo()
{
    //获取固定长度失败，如直播流无时长信息，则不发送当前播放位置
    m_duration = m_avFormatContext->duration / AV_TIME_BASE;
    if(m_duration < 0)
    {
        m_isSendPosition = false;
    }

    //获取视频流index
    m_videoStreamIndex = av_find_best_stream(m_avFormatContext, AVMEDIA_TYPE_VIDEO, -1, -1, &m_videoDecoder, 0);
    if (m_videoStreamIndex < 0)
    {
        qDebug() << "find video stream index error";
        return false;
    }

    //获取视频流
    AVStream *videoStream = m_avFormatContext->streams[m_videoStreamIndex];
    m_videoFirstPts = videoStream->start_time;
    m_frameRate = av_q2d(videoStream->r_frame_rate);

    //防止获取的帧率异常
    if(m_frameRate < 15 && m_frameRate > 35)
    {
        m_frameRate = 25;
    }

    //获取视频流解码器,或者指定解码器
    m_videoCodecCtx = videoStream->codec;
    m_videoDecoder = avcodec_find_decoder(m_videoCodecCtx->codec_id);

    if (m_videoDecoder == NULL)
    {
        qDebug() <<  "video decoder not found";
        return false;
    }

    //打开视频解码器 设置加速解码
    m_videoCodecCtx->lowres = m_videoDecoder->max_lowres;
    m_videoCodecCtx->flags2 |= AV_CODEC_FLAG2_FAST;
    int result = avcodec_open2(m_videoCodecCtx, m_videoDecoder, NULL);
    if (result < 0)
    {
        qDebug() <<"open video codec error";
        return false;
    }



    //获取分辨率大小
    m_videoWidth = videoStream->codec->width;
    m_videoHeight = videoStream->codec->height;
    if (m_videoWidth == 0 || m_videoHeight == 0)
    {
        qDebug() << "find width height error";
        return false;
    }

    //分配对象内存 退出后释放
    m_videoFrame = av_frame_alloc();
    m_videoFrameDst = av_frame_alloc();
    m_videoFilterFrame = av_frame_alloc();

    int byte = avpicture_get_size(AV_PIX_FMT_RGB32, m_videoWidth, m_videoHeight);
    m_videoData = (uint8_t *)av_malloc(byte * sizeof(uint8_t));
    if (!m_videoData)
    {
        av_free(m_videoData);
        qDebug() << "videoData malloc fail";
        return false;
    }

    //定义像素格式
    AVPixelFormat srcFormat = m_videoCodecCtx->pix_fmt;  //AV_PIX_FMT_YUV420P
    AVPixelFormat dstFormat = AV_PIX_FMT_RGB32;

    //默认最快速度的解码采用的SWS_FAST_BILINEAR参数,可能会丢失部分图片数据,可以自行更改成其他参数
    int flags = SWS_BILINEAR;

    //开辟缓存存储一帧数据到videoData,设置转换  videoFrameDst->data指向videoData
    av_image_fill_arrays(m_videoFrameDst->data, m_videoFrameDst->linesize, m_videoData, dstFormat, m_videoWidth, m_videoHeight, 1);
    m_videoSwsCtx = sws_getContext( m_videoWidth,  m_videoHeight, srcFormat,  m_videoWidth,  m_videoHeight, dstFormat, flags, NULL, NULL, NULL);

    QString videoInfo = QString("视频流信息 -> 索引: %1  解码: %2  时长: %3 秒  分辨率: %4*%5")
            .arg( m_videoStreamIndex)
            .arg( m_videoDecoder->name)
            .arg( m_duration)
            .arg( m_videoWidth).arg( m_videoHeight);

    qDebug() << videoInfo;
    return true;
}

bool ReadThread::setOther()
{
    m_avPacket = av_packet_alloc();
    return true;
}

void ReadThread::transVideoPacket(AVPacket *packet)
{
    if (m_videoFirstPts > AV_TIME_BASE)
    {
        packet->pts -= m_videoFirstPts;
        packet->dts = packet->pts;
    }

    if(!m_audioDevice)
    {

        timeDelay(m_avFormatContext,m_avPacket);
    }

    decodeVideoPacket(packet);
}

void ReadThread::decodeVideoPacket(AVPacket *packet)
{
    m_frameFinish = avcodec_send_packet(m_videoCodecCtx, packet);
    if (m_frameFinish < 0)
    {
        return;
    }

    m_frameFinish = avcodec_receive_frame(m_videoCodecCtx, m_videoFrame);

    if(m_frameFinish >= 0)
    {
        //根据功能选择解码帧还是加水印后的帧
        AVFrame *readyFrame = m_videoFrame;
        if(m_enableFilter)
        {
            //解码后的frame添加至filtergraph
            if (av_buffersrc_add_frame(m_buffersrc_ctx, m_videoFrame) < 0)
            {
                qDebug() << "Error while feeding the filtergraph";
            }

            //filtergraph中取出处理好的frame
            if(av_buffersink_get_frame(m_buffersink_ctx, m_videoFilterFrame) < 0)
            {
                qDebug() << "av_buffersink_get_frame error";
            }
            else
            {
                readyFrame = m_videoFilterFrame;
            }
        }

        //将解码后的frame数据转换
        sws_scale(m_videoSwsCtx, (const uint8_t *const *)readyFrame->data, readyFrame->linesize, 0, m_videoHeight, m_videoFrameDst->data, m_videoFrameDst->linesize);

        //构造QImage videoFrameDst->data[0]指向的就是videoData，二者等同
        QImage image((uchar *)m_videoData, m_videoWidth, m_videoHeight, QImage::Format_RGB32);
        if (!image.isNull())
        {
            emit sendImage(image);
        }

        if(m_bSnapshot)
        {
            QPixmap pixPicture = QPixmap::fromImage(image);
            QString sPath = folder_name;
            QDate date = QDate::currentDate();
            QTime time = QTime::currentTime();
            QString name = QString("%1%2-%3-%4-%5-%6%7%8.jpg").arg(sPath).arg("/").arg(date.year()). \
                    arg(date.month()).arg(date.day()).arg(time.hour()).arg(time.minute()). \
                    arg(time.second());

            pixPicture.save(name);
            m_bSnapshot = false;

        }

        //获取当前帧的播放时间  avPacket与videoFrame pts相同为同一时刻，避免水印影响统一使用packet的pts
        if(m_isSendPosition)
        {
            int curtime = packet->pts * av_q2d(m_avFormatContext->streams[m_videoStreamIndex]->time_base);
            if(curtime != m_frameTime)
            {
                m_frameTime = curtime;
                emit sendPlayPosition(m_frameTime);
            }
        }

        //释放资源引用
        av_frame_unref(m_videoFrame);
        if(m_enableFilter)
        {
            av_frame_unref(m_videoFilterFrame);
        }
    }
}

void ReadThread::freeResources()
{
    if (m_videoSwsCtx != NULL)
    {
        sws_freeContext(m_videoSwsCtx);
        m_videoSwsCtx = NULL;
    }

    if (m_audioSwrCtx != NULL)
    {
        swr_free(&m_audioSwrCtx);
        m_audioSwrCtx = NULL;
    }

    if (m_avPacket != NULL)
    {
        av_packet_free(&m_avPacket);
        m_avPacket = NULL;
    }

    if (m_videoFrame != NULL)
    {
        av_frame_free(&m_videoFrame);
        m_videoFrame = NULL;
    }

    if (m_videoFrameDst != NULL)
    {
        av_frame_free(&m_videoFrameDst);
        m_videoFrameDst = NULL;
    }

    if (m_videoFilterFrame != NULL)
    {
        av_frame_free(&m_videoFilterFrame);
        m_videoFilterFrame = NULL;
    }

    if (m_audioFrame != NULL)
    {
        av_frame_free(&m_audioFrame);
        m_audioFrame = NULL;
    }

    if (m_videoCodecCtx != NULL)
    {
        avcodec_close(m_videoCodecCtx);
        m_videoCodecCtx = NULL;
    }

    if (m_audioCodecCtx != NULL)
    {
        avcodec_close(m_audioCodecCtx);
        m_audioCodecCtx = NULL;
    }

    if (m_avFormatContext != NULL)
    {
        avformat_close_input(&m_avFormatContext);
        m_avFormatContext = NULL;
    }

    if(m_filterInputs != NULL)
    {
        avfilter_inout_free(&m_filterInputs);
        m_filterInputs = NULL;
    }

    if(m_filterOutputs != NULL)
    {
        avfilter_inout_free(&m_filterOutputs);
        m_filterOutputs = NULL;
    }

    if(m_filter_graph != NULL)
    {
        avfilter_graph_free(&m_filter_graph);
        m_filter_graph = NULL;
    }

    av_dict_free(&m_options);
}

qint64 ReadThread::getPacketPts(AVPacket *packet)
{
    int64_t pts = 0;
    if(packet->dts == AV_NOPTS_VALUE && packet->pts && packet->pts != AV_NOPTS_VALUE)
    {
        pts = packet->pts;
    }
    else if (packet->dts != AV_NOPTS_VALUE)
    {
        pts = packet->dts;
    }
    return pts;
}

qint64 ReadThread::calcDelayTime(AVFormatContext *formatCtx, AVPacket *packet)
{
    //播放速度处理
    int64_t pts = getPacketPts(packet);
    int64_t newPts = pts * m_playSpeed;
    int64_t lastPts = pts * m_lastPlaySpeed;

    //当前视音频帧应该显示的时刻
    AVRational time_base = formatCtx->streams[packet->stream_index]->time_base;
    AVRational time_base_q = {1, AV_TIME_BASE};
    int64_t lastPts_time = 0;
    int64_t newPts_time = av_rescale_q(newPts, time_base, time_base_q);

    //切换播放速度
    if(m_switchSpeed)
    {
        lastPts_time = av_rescale_q(lastPts, time_base, time_base_q);
        int64_t correction = lastPts_time - newPts_time;
        m_startPrecessTime += correction;

        m_lastPlaySpeed = m_playSpeed;
        m_switchSpeed = false;
    }

    //开始播放时刻到此刻的时间差值
    int64_t now_time = av_gettime() - m_startPrecessTime;

    //计算差值 进行延时或者无延时跟进
    int64_t offset_time = newPts_time - now_time;
    return offset_time;
}

void ReadThread::timeDelay(AVFormatContext *formatCtx, AVPacket *packet)
{
    qint64 offset_time = calcDelayTime(formatCtx, packet);
    if(offset_time>0 && offset_time < 1*1000*1000)
    {
        av_usleep(offset_time);
    }
}

bool ReadThread::reconnect()
{
    QThread::sleep(1);
    bool ret = initInput();
    return ret;
}

void ReadThread::run()
{
    m_frameTime = 0;
    m_pauseTime = 0;
    //  m_switchSpeed = false;
    // m_lastSpeedLevel = 1;
    m_lastPlaySpeed = 1;
    m_playSpeed = 1;


    m_startPrecessTime = av_gettime();

    while (m_isRun) {

        if(m_isFirstInit)
        {
            bool ret = initInput();
            if(!ret)
            {
                emit sendPlayError();
                break;
            }
            m_isFirstInit = false;
            emit sendPlayStart();
        }

        if(m_isPause)
        {
            msleep(50);
            continue;
        }

        if(av_read_frame(m_avFormatContext,m_avPacket)>= 0)
        {
             m_hasVideoStream = true;
            int index = m_avPacket->stream_index;
            if (index == m_videoStreamIndex)
            {
                transVideoPacket(m_avPacket);
            }
        }else {
            m_hasVideoStream = false;
            if(!reconnect())
            {
                break;
            }
        }

        //save video file
        if(isSave)
        {
            if(isFirstInitSave)
            {
                initSaveFile();
                isFirstInitSave = false;
            }

            if(saveStatus)
            {
                startSaveData(m_avPacket);
            }
            else
            {
                stopSaveData();
            }
        }
        av_packet_unref(m_avPacket);
    }

    m_isRun = false;
    m_isFirstInit = false;
    m_isPause = false;
    freeResources();
    emit sendPlayFinish();
}

void ReadThread::setPlayUrl(const QString &playUrl)
{
    this->m_playUrl = playUrl;
    m_isUsbCamera = playUrl.startsWith("video");
}

void ReadThread::startPlay()
{
    m_isRun = true;
    m_isFirstInit = true;
    m_isPause = false;
}

void ReadThread::stopPlay()
{
    m_isRun = false;
}

void ReadThread::pausePlay()
{
    m_pauseTime = av_gettime();
    m_isPause = true;
}

void ReadThread::nextPlay()
{
    int64_t offset = av_gettime() -  m_pauseTime;
    m_startPrecessTime += offset;
    m_isPause = false;
}
void ReadThread::snapShot()
{
    m_bSnapshot =true;
}

void ReadThread::initSaveFile()
{
    initSaveOk = false;
    //开辟一个格式上下文用来处理视频流输出
    std::string tempName = saveFileName.toStdString();
    const char *filename = tempName.c_str();
    int stream_index = 0;
    int ret = 0;
    avformat_alloc_output_context2(&m_formatOut, NULL, "mp4", filename);

    m_nMappingSize = m_avFormatContext->nb_streams;
    m_pStreamMapping = (int*)av_mallocz_array(m_nMappingSize, sizeof(*m_pStreamMapping));
    if (!m_pStreamMapping)
    {
        return;
    }

     //复制参数
    for (int i = 0; i < m_avFormatContext->nb_streams; i++)
    {
        AVStream *pOutStream;
        AVStream *pInStream = m_avFormatContext->streams[i];
        AVCodecParameters *pInCodecpar = pInStream->codecpar;
        if (/*pInCodecpar->codec_type != AVMEDIA_TYPE_AUDIO &&*/
            pInCodecpar->codec_type != AVMEDIA_TYPE_VIDEO &&
            pInCodecpar->codec_type != AVMEDIA_TYPE_SUBTITLE)
        {
            m_pStreamMapping[i] = -1;
            continue;
        }
        // fill the stream index.
        m_pStreamMapping[i] = stream_index++;

        // copy the new codec prameters.
        pOutStream = avformat_new_stream(m_formatOut, nullptr);
        if (!pOutStream)
        {
            return;
        }

      ret = avcodec_parameters_copy(pOutStream->codecpar, pInCodecpar);
        if (ret < 0)
        {
            return;
        }
        pOutStream->codecpar->codec_tag = 0;
    }

    //打开输出文件
    if(!(m_formatOut->oformat->flags & AVFMT_NOFILE))
    {
        ret = avio_open(&m_formatOut->pb, filename, AVIO_FLAG_WRITE);
        if(ret < 0)
        {
            qDebug() << "Could not open output file" << ret;
            return;
        }
    }


    //写入头部标识
    ret = avformat_write_header(m_formatOut, NULL);
    if(ret < 0)
    {
        qDebug() << "avformat_write_header error" << ret;
        return;
    }
    initSaveOk = true;
}

void ReadThread::startSaveData(AVPacket *packet)
{
    if(!initSaveOk)
    {
        stopSaveData();
        return;
    }

    AVStream *pInStream, *pOutStream;

    if(m_bFirstGoP == false)
    {
        if(packet->flags != AV_PKT_FLAG_KEY)
        {
            return; // first frame must be I frame.
        }
        else
        {
            m_bFirstGoP = true;
        }
    }

    pInStream  = m_avFormatContext->streams[packet->stream_index];
    if (packet->stream_index >= m_nMappingSize ||
        m_pStreamMapping[packet->stream_index] < 0)
    {
        return;
    }

    packet->stream_index = m_pStreamMapping[packet->stream_index];
    pOutStream = m_formatOut->streams[packet->stream_index];

    av_packet_rescale_ts(packet, pInStream->time_base, pOutStream->time_base);
    packet->pos = -1;

    av_interleaved_write_frame(m_formatOut, packet);
}

void ReadThread::stopSaveData()
{
    if(m_formatOut == nullptr)
    {
        return;
    }

    //写入结束标识
    if(initSaveOk)
    {
        av_write_trailer(m_formatOut);
    }

    avcodec_close(m_formatOut->streams[0]->codec);
    av_freep(&m_formatOut->streams[0]->codec);
    av_freep(&m_formatOut->streams[0]);
    avio_close(m_formatOut->pb);
    av_free(m_formatOut);
    m_formatOut = nullptr;
    saveCount = 0;

    isSave = false;
    initSaveOk = false;
    isFirstInitSave = true;
}

void ReadThread::startSaveFile(const QString &path)
{
    initSaveOk = false;
    saveCount = 0;
    if(m_videoStreamIndex < 0)
    {
        return;
    }
    if(path.isEmpty())
    {
        return;
    }
    this->saveFileName = path;
    isSave = true;
    isFirstInitSave = true;
    saveStatus = true;
}

void ReadThread::stopSaveFile()
{
    saveStatus = false;
}


