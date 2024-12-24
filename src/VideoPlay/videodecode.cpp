#include "videodecode.h"
#include <QDebug>
#include <QImage>
#include <QMutex>
#include <qdatetime.h>
#include <QPixmap>


extern "C" {        // 用C规则编译指定的代码
#include "./libavcodec/avcodec.h"
#include "./libavformat/avformat.h"
#include "./libavformat/avio.h"
#include "./libavutil/opt.h"
#include "./libavutil/time.h"
#include "./libavutil/imgutils.h"
#include "./libswscale/swscale.h"
#include "./libswresample/swresample.h"
#include "./libavutil/avutil.h"
#include "./libavutil/ffversion.h"
#include "./libavutil/frame.h"
#include "./libavutil/pixdesc.h"
#include "./libavutil/imgutils.h"
#include "./libavfilter/avfilter.h"
#include <./libavfilter/buffersink.h>
#include <./libavfilter/buffersrc.h>
#include "./libavdevice/avdevice.h"
}

#define ERROR_LEN 1024  // 异常信息数组长度
#define PRINT_LOG 1

VideoDecode::VideoDecode(QObject *parent):QObject(parent)
{
    initFFmpeg();      // 5.1.2版本不需要调用了
    m_error = new char[ERROR_LEN];
}

VideoDecode::~VideoDecode()
{
    close();
}

/**
 * @brief 初始化ffmpeg库（整个程序中只需加载一次）
 *        旧版本的ffmpeg需要注册各种文件格式、解复用器、对网络库进行全局初始化。
 *        在新版本的ffmpeg中纷纷弃用了，不需要注册了
 */
void VideoDecode::initFFmpeg()
{
    static bool isFirst = true;
    static QMutex mutex;
    QMutexLocker locker(&mutex);
    if(isFirst)
    {
        //注册库中所有可用的文件格式和解码器
        av_register_all();
        //初始化网络流格式,使用网络流时必须先执行
        avformat_network_init();
        //初始化设备
        avdevice_register_all();
        //初始化过滤器
        avfilter_register_all();
    }
}

/**
 * @brief      打开媒体文件，或者流媒体，例如rtmp、strp、http
 * @param url  视频地址
 * @return     true：成功  false：失败
 */
bool VideoDecode::open(const QString &url)
{
    if(url.isNull())
    {
        return false;
    }

    //设置缓存大小,1080p可将值调大
    av_dict_set(&dict, "buffer_size", "8192000", 0);
    //以tcp方式打开,如果以udp方式打开将tcp替换为udp
    av_dict_set(&dict, "rtsp_transport", "tcp", 0);
    //设置超时断开连接时间,单位微秒,3000000表示3秒
    av_dict_set(&dict, "stimeout", "3000000", 0);
    //设置最大时延,单位微秒,1000000表示1秒
    av_dict_set(&dict, "max_delay", "1000000", 0);
    //自动开启线程数
    av_dict_set(&dict, "threads", "auto", 0);

     m_formatContext = avformat_alloc_context();

    qInfo()<<"url:"<<url;
    // 打开输入流并返回解封装上下文
    int ret = avformat_open_input(&m_formatContext,          // 返回解封装上下文
                                  url.toStdString().data(),  // 打开视频地址
                                  nullptr,                   // 如果非null，此参数强制使用特定的输入格式。自动选择解封装器（文件格式）
                                  &dict);                    // 参数设置

    // 打开视频失败
    if(ret < 0)
    {
        showError(ret);
        free();
        return false;
    }

    // 读取媒体文件的数据包以获取流信息。
    ret = avformat_find_stream_info(m_formatContext, nullptr);
    if(ret < 0)
    {
        showError(ret);
        free();
        return false;
    }

    m_totalTime = m_formatContext->duration / (AV_TIME_BASE / 1000); // 计算视频总时长（毫秒）

#if PRINT_LOG
    qDebug() << QString("video total time：%1 ms，[%2]").arg(m_totalTime).arg(QTime::fromMSecsSinceStartOfDay(int(m_totalTime)).toString("HH:mm:ss zzz"));
#endif

    // 通过AVMediaType枚举查询视频流ID（也可以通过遍历查找），最后一个参数无用
    m_videoIndex = av_find_best_stream(m_formatContext, AVMEDIA_TYPE_VIDEO, -1, -1, &m_videoDecoder, 0);

    if(m_videoIndex < 0)
    {
        showError(m_videoIndex);
        free();
        return false;
    }

    AVStream* videoStream = m_formatContext->streams[m_videoIndex];  // 通过查询到的索引获取视频流

    // 分配AVCodecContext并将其字段设置为默认值。
    m_codecContext = videoStream->codec;
    m_videoFirstPts = videoStream->start_time;
    // 通过解码器ID获取视频解码器（新版本返回值必须使用const）
    // m_videoDecoder = avcodec_find_decoder(videoStream->codecpar->codec_id);
    m_videoDecoder = avcodec_find_decoder(m_codecContext->codec_id);

    if(!m_videoDecoder)
    {
        qDebug() <<  "video decoder not found";
        return false;
    }
    m_totalFrames = videoStream->nb_frames;

    //m_codecContext = avcodec_alloc_context3(codec);

    if(!m_codecContext)
    {
#if PRINT_LOG
        qWarning() << "创建视频解码器上下文失败！";
#endif
        free();
        return false;
    }

    // 使用视频流的codecpar为解码器上下文赋值
    //    ret = avcodec_parameters_to_context(m_codecContext, videoStream->codecpar);
    //    if(ret < 0)
    //    {
    //        showError(ret);
    //        free();
    //        return false;
    //    }
    m_codecContext->lowres = m_videoDecoder->max_lowres;
    m_codecContext->flags2 |= AV_CODEC_FLAG2_FAST;    // 允许不符合规范的加速技巧。
    //  m_codecContext->thread_count = 8;                 // 使用8线程解码

    // 获取视频图像分辨率（AVStream中的AVCodecContext在新版本中弃用，改为使用AVCodecParameters）
    m_size.setWidth(videoStream->codecpar->width);
    m_size.setHeight(videoStream->codecpar->height);
    m_frameRate = rationalToDouble(&videoStream->avg_frame_rate);  // 视频帧率


#if PRINT_LOG
    qDebug() << QString("Resolution: [w:%1, h:%2] Frame rate:%3 Total frames:%4 Decoder：%5")
                .arg(m_size.width()).arg(m_size.height()).arg(m_frameRate).arg(m_totalFrames).arg(m_videoDecoder->name);
#endif



    // 初始化解码器上下文，如果之前avcodec_alloc_context3传入了解码器，这里设置NULL就可以
    ret = avcodec_open2(m_codecContext, m_videoDecoder, nullptr);
    if(ret < 0)
    {
        showError(ret);
        free();
        return false;
    }

    m_packet = av_packet_alloc();
    m_frame = av_frame_alloc();
    m_frameDst = av_frame_alloc();

    // 分配图像空间
    int size = avpicture_get_size(AV_PIX_FMT_RGB32, m_size.width(), m_size.height());//av_image_get_buffer_size(AV_PIX_FMT_RGBA, m_size.width(), m_size.height(), 4);
    //m_buffer = new uchar[size + 1000];    // 这里多分配1000个字节就基本不会出现拷贝超出的情况了，反正不缺这点内存
    m_buffer = (uint8_t *)av_malloc(size * sizeof(uint8_t));
    if (!m_buffer)
    {
        av_free(m_buffer);
        qDebug() << "videoData malloc fail";
        return false;
    }

    //定义像素格式
    AVPixelFormat srcFormat = m_codecContext->pix_fmt;  //AV_PIX_FMT_YUV420P
    AVPixelFormat dstFormat = AV_PIX_FMT_RGB32;

    //默认最快速度的解码采用的SWS_FAST_BILINEAR参数,可能会丢失部分图片数据,可以自行更改成其他参数
    int flags = SWS_BILINEAR;
    //开辟缓存存储一帧数据到videoData,设置转换  videoFrameDst->data指向videoData
    av_image_fill_arrays(m_frameDst->data, m_frameDst->linesize, m_buffer, dstFormat, m_size.width(), m_size.height(), 1);
    m_swsContext = sws_getContext(m_size.width(), m_size.height(), srcFormat, m_size.width(), m_size.height(), dstFormat, flags, NULL, NULL, NULL);
    m_end = false;
    return true;
}

/**
 * @brief
 * @return
 */
bool VideoDecode::read()
{
    // 如果没有打开则返回
    if(!m_formatContext)
    {
        return false;
    }
    // 读取下一帧数据
    int readRet = av_read_frame(m_formatContext, m_packet);
    if(readRet < 0)
    {
        //avcodec_send_packet(m_codecContext, m_packet); // 读取完成后向解码器中传如空AVPacket，否则无法读取出最后几帧
        return false;
    }
    else
    {
        if(m_packet->stream_index == m_videoIndex)     // 如果是图像数据则进行解码
        {
            if (m_videoFirstPts > AV_TIME_BASE)
            {
                m_packet->pts -= m_videoFirstPts;
                m_packet->dts = m_packet->pts;
            }

            m_frameFinish = avcodec_send_packet(m_codecContext, m_packet);

            if (m_frameFinish < 0)
            {
                return false ;
            }
            m_frameFinish = avcodec_receive_frame(m_codecContext, m_frame);

            if(m_frameFinish >= 0)
            {
                AVFrame *readyFrame = m_frame;
                //将解码后的frame数据转换
                sws_scale(m_swsContext, (const uint8_t *const *)readyFrame->data, readyFrame->linesize, 0, m_size.height(), m_frameDst->data, m_frameDst->linesize);
                //构造QImage videoFrameDst->data[0]指向的就是videoData，二者等同
                QImage image((uchar *)m_buffer, m_size.width(), m_size.height(), QImage::Format_RGB32);
                if (!image.isNull())
                {
                    emit updateImage(image);
                }

                //截图
                if(m_bSnapshot)
                {
                    QPixmap pixPicture = QPixmap::fromImage(image);
                    QString sPath = "./";
                    QDate date = QDate::currentDate();
                    QTime time = QTime::currentTime();
                    m_sSnapPath = QString("%1%2-%3-%4-%5%6%7.jpg").arg(sPath).arg(date.year()). \
                            arg(date.month()).arg(date.day()).arg(time.hour()).arg(time.minute()). \
                            arg(time.second());
                    pixPicture.save(m_sSnapPath, "PNG");
                    m_bSnapshot = false;
                }
                //释放资源引用
                av_frame_unref(m_frame);
            }
        }

    }

     av_packet_unref(m_packet);
      return true;
}
/**
 * @brief 关闭视频播放并释放内存
 */
void VideoDecode::close()
{
  //  clear();
    free();

    m_totalTime     = 0;
    m_videoIndex    = 0;
    m_totalFrames   = 0;
    m_obtainFrames  = 0;
    m_pts           = 0;
    m_frameRate     = 0;
    m_size          = QSize(0, 0);
}

/**
 * @brief  视频是否读取完成
 * @return
 */
bool VideoDecode::isEnd()
{
    return m_end;
}

/**
 * @brief    返回当前帧图像播放时间
 * @return
 */
const qint64 &VideoDecode::pts()
{
    return m_pts;
}

void VideoDecode::Snapshot()
{
    qInfo()<<"VideoDecode::Snapshot()";
   m_bSnapshot = true;
}

/**
 * @brief        显示ffmpeg函数调用异常信息
 * @param err
 */
void VideoDecode::showError(int err)
{
#if PRINT_LOG
    memset(m_error, 0, ERROR_LEN);        // 将数组置零
    av_strerror(err, m_error, ERROR_LEN);
    qWarning()<<__FUNCTION__<<__LINE__ << "DecodeVideo Error："<< m_error;
#else
    Q_UNUSED(err)
#endif
}

/**
 * @brief          将AVRational转换为double，用于计算帧率
 * @param rational
 * @return
 */
qreal VideoDecode::rationalToDouble(AVRational* rational)
{
    qreal frameRate = (rational->den == 0) ? 0 : (qreal(rational->num) / rational->den);
    return frameRate;
}

/**
 * @brief 清空读取缓冲
 */
void VideoDecode::clear()
{
     //因为avformat_flush不会刷新AVIOContext (s->pb)。如果有必要，在调用此函数之前调用avio_flush(s->pb)。
    if(m_formatContext && m_formatContext->pb)
    {
        avio_flush(m_formatContext->pb);
    }
    if(m_formatContext)
    {
        avformat_flush(m_formatContext);   // 清理读取缓冲
    }
}

void VideoDecode::free()
{
    // 释放上下文swsContext。
    if(m_swsContext != nullptr)
    {
        sws_freeContext(m_swsContext);
        m_swsContext = nullptr;             // sws_freeContext不会把上下文置NULL
    }
    // 释放编解码器上下文和与之相关的所有内容，并将NULL写入提供的指针
    if(m_codecContext!= nullptr)
    {
        avcodec_free_context(&m_codecContext);
        m_codecContext = nullptr;
    }
    // 关闭并失败m_formatContext，并将指针置为null
    if(m_formatContext!= nullptr)
    {
        avformat_close_input(&m_formatContext);
        m_formatContext = nullptr;
    }

    if(m_frame!= nullptr)
    {
        av_frame_free(&m_frame);
        m_frame = nullptr;
    }
    if(m_buffer!= nullptr)
    {
        delete [] m_buffer;
        m_buffer = nullptr;
    }

    // 释放参数字典
    if(dict!= nullptr)
    {
        av_dict_free(&dict);
        dict = nullptr;
    }


    if (m_frameDst != nullptr)
    {
        av_frame_free(&m_frameDst);
        m_frameDst = nullptr;
    }
    if(m_packet!= nullptr)
    {
        av_packet_free(&m_packet);
        m_packet = nullptr;
    }
}
