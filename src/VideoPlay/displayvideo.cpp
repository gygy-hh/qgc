#include "displayvideo.h"
#include <QTimer>
#include <QPainter>
DisplayVideo::DisplayVideo()
{
    initFFmpegLib();
    initState();
    udpSendControlSocket = new QUdpSocket(this);
}

DisplayVideo::~DisplayVideo()
{
    close();
}

void DisplayVideo::initFFmpegLib()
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

void DisplayVideo::initState()
{
    image = QImage();
    m_readThread = new ReadThread(this);
    connect(m_readThread, &ReadThread::sendImage, this, &DisplayVideo::updateImage);
    connect(m_readThread, &ReadThread::sendPlayStart, this, &DisplayVideo::threadPlayStart);
    connect(m_readThread, &ReadThread::sendPlayError, this, &DisplayVideo::threadPlayError);
    connect(m_readThread, &ReadThread::sendPlayFinish, this, &DisplayVideo::threadPlayFinish);
    connect(m_readThread, &ReadThread::sendPlayPosition, this, &DisplayVideo::threadPlayPosition);
}

void DisplayVideo::setPlayUrl(const QString &url)
{
    m_readThread->setPlayUrl(url);
    emit playUrlChanged(url);
}

void DisplayVideo::open()
{
    qDebug()<<"open";
    int delayMs = 30;
    if (m_readThread->isRunning())
    {
        close();
        delayMs = 200;
    }

    QTimer::singleShot(delayMs, this, [=]()
    {
        playStatus = Play_Default;
        clear();
        emit  waitProgress();
        m_readThread->setPlayUrl(strVideoPath);
        m_readThread->startPlay();
        m_readThread->start();
    });
}


void DisplayVideo::close()
{
    if (m_readThread->isRunning())
    {
        m_readThread->stopPlay();
        m_readThread->quit();
        m_readThread->wait(150);
    }
    QTimer::singleShot(50, this, &DisplayVideo::clear);
}

void DisplayVideo::pause()
{
    m_readThread->pausePlay();
}

void DisplayVideo::next()
{
    m_readThread->nextPlay();
}

void DisplayVideo::clear()
{
    image = QImage();
    this->update();
}

void DisplayVideo::msSleep(int msec)
{
    QEventLoop loop;
    QTimer::singleShot(msec,&loop,SLOT(quit()));
    loop.exec();
}

void DisplayVideo::saveAddresses(const QStringList &addresses)
{

}

QStringList DisplayVideo::loadAddresses()
{
      return QStringList();
}

void DisplayVideo::updateImage(const QImage &image)
{
    if(image.isNull())
    {
        return;
    }

    this->image = image;
    this->update();
}

void DisplayVideo::threadPlayStart()
{
    playStatus = Play_Start;
    emit sendPlayStart();
}

void DisplayVideo::threadPlayError()
{
    playStatus = Play_Error;
    emit sendPlayError();
    update();
}

void DisplayVideo::threadPlayFinish()
{
  //  playStatus = Play_Finish;
    QTimer::singleShot(500, this, [=](){
        qDebug() << "------------ Restart Video ------------------";
        open();
    });

    emit sendPlayFinish();
}

void DisplayVideo::threadPlayPosition(int sec)
{
    emit sendPlayPosition(sec);
}

void DisplayVideo::paint(QPainter *paint)
{
    if(!image.isNull())
    {
        paint->setRenderHints(QPainter::Antialiasing | QPainter::SmoothPixmapTransform);
        paint->drawImage(QRect(0, 0, this->width(), this->height()), image);
    }

    if(playStatus == PlayStatus::Play_Error)
    {
        QPen pen;
        pen.setColor(QColor(0,255,0));
        paint->setPen(pen);
        paint->drawText(QRect(0, 0, this->width(), this->height()),Qt::AlignCenter,tr("play error"));
    }
}


void DisplayVideo::sendScreenPoint(int x, int y)
{
    if(x == 8000 && y==8000)
    {
        target_x =  x;
        target_y =  y;

    }else {
        target_x =   image.width()*x/this->width();
        target_y =   image.height()*y/this->height();
    }
    controlData.target_x = target_x;
    controlData.target_y = target_y;
    controlData.frame = 0xff;

    sendUdpData(controlData);
}

QStringList DisplayVideo::getUrlIp(const QString &strText)
{
    qInfo()<<"111"<<strText;
    // QString url; //rtsp://192.168.1.111:8554/live
    if(!strText.isEmpty())
    {
        qInfo()<<"1112222"<<strText;
        //       QStringList getIpAddress(const QString & strText)
        //       {
        QStringList strList;
        QRegExp rx("(25[0-5]|2[0-4]\\d|[0-1]\\d{2}|[1-9]?\\d)\\.(25[0-5]|2[0-4]\\d|[0-1]\\d{2}|[1-9]?\\d)\\.(25[0-5]|2[0-4]\\d|[0-1]\\d{2}|[1-9]?\\d)\\.(25[0-5]|2[0-4]\\d|[0-1]\\d{2}|[1-9]?\\d)");
        QString strRemain = strText;
        int nPos = rx.indexIn(strRemain);
        int nLenth = rx.matchedLength();

        while (nPos >= 0 && nLenth > 0)
        {
            strList.push_back(strRemain.mid(nPos, nLenth));

            strRemain = strRemain.mid(nPos + nLenth, strRemain.length() - (nPos + nLenth));
            nPos = rx.indexIn(strRemain);
            nLenth = rx.matchedLength();
        }
        return strList;
        // }
    }
    qInfo()<<"222"<<strText;
    return QStringList("");
}

void DisplayVideo::sendUdpData(const ControlData &data)
{
    QStringList ip=  getUrlIp(strVideoPath);
    qInfo()<<ip.at(0)<<data.frame<<data.target_x<<data.target_y<<sizeof(data);
    udpSendControlSocket->writeDatagram((char*)&data,sizeof(ControlData),QHostAddress(ip.at(0)),8088);
}


void DisplayVideo::setStrVideoPath(const QString &value)
{
    strVideoPath = value;
    emit  strVideoPathChanged(strVideoPath);
}

void DisplayVideo::snapshot()
{
    m_readThread->snapShot();
}

void DisplayVideo::startSaveFile(const QString &path)
{
    QString videoPath = path;
    if(videoPath.isEmpty())
    {
        QString videoName = QDateTime::currentDateTime().toString("yyyyMMddhhmmss");
        videoPath = QString("./%1.mp4").arg(videoName);
    }
    m_readThread->startSaveFile(videoPath);
}

void DisplayVideo::stopSaveFile()
{
    m_readThread->stopSaveFile();
}
