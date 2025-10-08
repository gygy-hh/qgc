/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "QGroundControlQmlGlobal.h"
#include "LinkManager.h"

#include <QSettings>
#include <QLineF>
#include <QPointF>
#include <QRandomGenerator>

// ---------- 查询本机有效 IPv4 地址 ----------
#include <QHostAddress>
#include <QNetworkInterface>
QHostAddress getLocalIPv4Address()
{
    const QList<QNetworkInterface>& interfaces = QNetworkInterface::allInterfaces();

    for (const QNetworkInterface& iface : interfaces) {
        if (iface.flags().testFlag(QNetworkInterface::IsUp) &&
            iface.flags().testFlag(QNetworkInterface::IsRunning) &&
            !iface.flags().testFlag(QNetworkInterface::IsLoopBack)) {

            for (const QNetworkAddressEntry& entry : iface.addressEntries()) {
                const QHostAddress& ip = entry.ip();
                if (ip.protocol() == QAbstractSocket::IPv4Protocol) {
                    return ip; // 返回第一个有效 IPv4 地址
                }
            }
        }
    }

    return QHostAddress(); // 无有效地址则返回 null address
}
// ---------- 查询本机有效 IPv4 地址 ----------

#pragma pack(push, 1)
struct FlightDataPacket {
    uint16_t sync_code;      // 0xEB90
    uint8_t  length;         // 固定 0x80
    uint8_t  sender_id;
    uint8_t  receiver_id;
    uint8_t  frame_type;
    uint8_t  command_id;
    uint8_t  frame_count;
    uint8_t  reserved1[7];   //  7

    int16_t  pitch;          //  2
    int16_t  roll;           //  2
    int16_t  yaw;            //  2

    uint8_t  reserved2[12];  // 12

    int32_t  latitude;       //  4
    int32_t  longitude;      //  4
    uint16_t altitude;       //  2

    uint8_t  reserved3[32];  // *** 协议规定 32 字节 ***

    uint8_t  id1;            // 0x24
    uint8_t  id2;            // 0x51
    uint8_t  id3;            // 0x59
    uint8_t  id4;            // 0x4A

    uint8_t  reserved4[14];  // 14

    float    air_speed;      //  4
    float    ground_speed;   //  4

    uint8_t  reserved5[25];  // 25

    uint16_t crc;            //  2
};
#pragma pack(pop)
static_assert(sizeof(FlightDataPacket) == 128, "FlightDataPacket size must be 128");

static const char* kQmlGlobalKeyName = "QGCQml";

const char* QGroundControlQmlGlobal::_flightMapPositionSettingsGroup =          "FlightMapPosition";
const char* QGroundControlQmlGlobal::_flightMapPositionLatitudeSettingsKey =    "Latitude";
const char* QGroundControlQmlGlobal::_flightMapPositionLongitudeSettingsKey =   "Longitude";
const char* QGroundControlQmlGlobal::_flightMapZoomSettingsKey =                "FlightMapZoom";

QGeoCoordinate   QGroundControlQmlGlobal::_coord = QGeoCoordinate(0.0,0.0);
double           QGroundControlQmlGlobal::_zoom = 2;

QGroundControlQmlGlobal::QGroundControlQmlGlobal(QGCApplication* app, QGCToolbox* toolbox)
    : QGCTool               (app, toolbox)
{
    // We clear the parent on this object since we run into shutdown problems caused by hybrid qml app. Instead we let it leak on shutdown.
    setParent(nullptr);

    // Load last coordinates and zoom from config file
    QSettings settings;
    settings.beginGroup(_flightMapPositionSettingsGroup);
    _coord.setLatitude(settings.value(_flightMapPositionLatitudeSettingsKey,    _coord.latitude()).toDouble());
    _coord.setLongitude(settings.value(_flightMapPositionLongitudeSettingsKey,  _coord.longitude()).toDouble());
    _zoom = settings.value(_flightMapZoomSettingsKey, _zoom).toDouble();
    _flightMapPositionSettledTimer.setSingleShot(true);
    _flightMapPositionSettledTimer.setInterval(1000);
    connect(&_flightMapPositionSettledTimer, &QTimer::timeout, [](){
        // When they settle, save flightMapPosition and Zoom to the config file
        QSettings settings;
        settings.beginGroup(_flightMapPositionSettingsGroup);
        settings.setValue(_flightMapPositionLatitudeSettingsKey, _coord.latitude());
        settings.setValue(_flightMapPositionLongitudeSettingsKey, _coord.longitude());
        settings.setValue(_flightMapZoomSettingsKey, _zoom);
    });
    connect(this, &QGroundControlQmlGlobal::flightMapPositionChanged, this, [this](QGeoCoordinate){
        if (!_flightMapPositionSettledTimer.isActive()) {
            _flightMapPositionSettledTimer.start();
        }
    });
    connect(this, &QGroundControlQmlGlobal::flightMapZoomChanged, this, [this](double){
        if (!_flightMapPositionSettledTimer.isActive()) {
            _flightMapPositionSettledTimer.start();
        }
    });


    // 启动时监听UDP数据
    startUdpListener();
}

QGroundControlQmlGlobal::~QGroundControlQmlGlobal()
{
}

void QGroundControlQmlGlobal::startUdpListener()
{
    /*
      本地串口助手测试
        远端 IP	226.0.0.22
        远端端口	7044
        本地 IP	你本机的实际 IPv4，例如：192.168.3.122（与你运行的代码中 getLocalIPv4Address() 相同）
        本地端口	任意未占用端口（如 12345）
        点击「打开」并发送任意文本，观察上位机是否收到数据：
    */
    if (_custom_udpSocket) {
        return;
    }

    _custom_udpSocket = new QUdpSocket(this);

    QString _targetIp = "226.0.0.22";
    QHostAddress groupAddress(_targetIp);
    quint16 port = 7044;

    // 修改绑定为本机 IP（不是 0.0.0.0）
    //QHostAddress localIp("192.168.100.235");

    QHostAddress localIp = getLocalIPv4Address();
    if (localIp.isNull()) {
        qWarning() << "未找到有效的本地 IPv4 地址";
        return;
    }
    qDebug() << "[ 查询本机 IPv4 ]" << localIp.toString();

    if (!_custom_udpSocket->bind(localIp, port, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint)) {
        qWarning() << "UDP 绑定失败";
        return;
    }

    // 输出用于调试
    qDebug() << "绑定成功，IP:" << localIp.toString() << "端口:" << port;

    // 加入多播组
    for (const QNetworkInterface& iface : QNetworkInterface::allInterfaces()) {
        if (iface.flags().testFlag(QNetworkInterface::IsUp)
            && iface.flags().testFlag(QNetworkInterface::IsRunning)
            && !iface.flags().testFlag(QNetworkInterface::IsLoopBack)) {

            bool ok = _custom_udpSocket->joinMulticastGroup(groupAddress, iface);
             qDebug() << "加入多播组 iface:" << iface.humanReadableName()
                      << "状态:" << (ok ? "成功" : "失败");
        }
    }

    connect(_custom_udpSocket, &QUdpSocket::readyRead, this, [this]() {
        while (_custom_udpSocket->hasPendingDatagrams()) {
            QByteArray data;
            data.resize(_custom_udpSocket->pendingDatagramSize());
            QHostAddress sender;
            quint16 senderPort;
            _custom_udpSocket->readDatagram(data.data(), data.size(), &sender, &senderPort);

            qDebug() << "[UDP 7044 收到]" << sender.toString() << ":" << senderPort
                     << data.toHex(' ');

            // 解析 UDP 数据
            receiveUdpBytes(data);
        }
    });

    qDebug() << "启动成功：监听多播 226.0.0.22:7044";
}

const uint8_t crc_table[512] = {
    0x00, 0x00, 0x89, 0x11, 0x12, 0x23, 0x9b, 0x32,
    0x24, 0x46, 0xad, 0x57, 0x36, 0x65, 0xbf, 0x74,
    0x48, 0x8c, 0xc1, 0x9d, 0x5a, 0xaf, 0xd3, 0xbe,
    0x6c, 0xca, 0xe5, 0xdb, 0x7e, 0xe9, 0xf7, 0xf8,
    0x81, 0x10, 0x08, 0x01, 0x93, 0x33, 0x1a, 0x22,
    0xa5, 0x56, 0x2c, 0x47, 0xb7, 0x75, 0x3e, 0x64,
    0xc9, 0x9c, 0x40, 0x8d, 0xdb, 0xbf, 0x52, 0xae,
    0xed, 0xDA, 0x64, 0xCB, 0xFF, 0xF9, 0x76, 0xE8,
    0x02, 0x21, 0x8B, 0x30, 0x10, 0x02, 0x99, 0x13,
    0x26, 0x67, 0xAF, 0x76, 0x34, 0x44, 0xBD, 0x55,
    0x4A, 0xAD, 0xC3, 0xBC, 0x58, 0x8E, 0xD1, 0x9F,
    0x6E, 0xEB, 0xE7, 0xFA, 0x7C, 0xC8, 0xF5, 0xD9,
    0x83, 0x31, 0x0A, 0x20, 0x91, 0x12, 0x18, 0x03,
    0xA7, 0x77, 0x2E, 0x66, 0xB5, 0x54, 0x3C, 0x45,
    0xCB, 0xBD, 0x42, 0xAC, 0xD9, 0x9E, 0x50, 0x8F,
    0xEF, 0xFB, 0x66, 0xEA, 0xFD, 0xD8, 0x74, 0xC9,
    0x04, 0x42, 0x8D, 0x53, 0x16, 0x61, 0x9F, 0x70,
    0x20, 0x04, 0xA9, 0x15, 0x32, 0x27, 0xBB, 0x36,
    0x4C, 0xCE, 0xC5, 0xDF, 0x5E, 0xED, 0xD7, 0xFC,
    0x68, 0x88, 0xE1, 0x99, 0x7A, 0xAB, 0xF3, 0xBA,
    0x85, 0x52, 0x0C, 0x43, 0x97, 0x71, 0x1E, 0x60,
    0xA1, 0x14, 0x28, 0x05, 0xB3, 0x37, 0x3A, 0x26,
    0xCD, 0xDE, 0x44, 0xCF, 0xDF, 0xFD, 0x56, 0xEC,
    0xE9, 0x98, 0x60, 0x89, 0xFB, 0xBB, 0x72, 0xaa,
    0x06, 0x63, 0x8F, 0x72, 0x14, 0x40, 0x9D, 0x51,
    0x22, 0x25, 0xAB, 0x34, 0x30, 0x06, 0xB9, 0x17,
    0x4E, 0xEF, 0xC7, 0xFE, 0x5C, 0xCC, 0xD5, 0xDD,
    0x6A, 0xA9, 0xE3, 0xB8, 0x78, 0x8A, 0xF1, 0x9B,
    0x87, 0x73, 0x0E, 0x62, 0x95, 0x50, 0x1C, 0x41,
    0xA3, 0x35, 0x2A, 0x24, 0xB1, 0x16, 0x38, 0x07,
    0xCF, 0xFF, 0x46, 0xEE, 0xDD, 0xDC, 0x54, 0xCD,
    0xEB, 0xB9, 0x62, 0xA8, 0xF9, 0x9A, 0x70, 0x8B,
    0x08, 0x84, 0x81, 0x95, 0x1A, 0xA7, 0x93, 0xB6,
    0x2C, 0xC2, 0xA5, 0xD3, 0x3E, 0xE1, 0xB7, 0xF0,
    0x40, 0x08, 0xC9, 0x19, 0x52, 0x2B, 0xDB, 0x3A,
    0x64, 0x4E, 0xED, 0x5F, 0x76, 0x6D, 0xFF, 0x7C,
    0x89, 0x94, 0x00, 0x85, 0x9B, 0xB7, 0x12, 0xA6,
    0xAD, 0xD2, 0x24, 0xC3, 0xBF, 0xF1, 0x36, 0xE0,
    0xC1, 0x18, 0x48, 0x09, 0xD3, 0x3B, 0x5A, 0x2A,
    0xE5, 0x5E, 0x6C, 0x4F, 0xF7, 0x7D, 0x7E, 0x6C,
    0x0A, 0xA5, 0x83, 0xB4, 0x18, 0x86, 0x91, 0x97,
    0x2E, 0xE3, 0xA7, 0xF2, 0x3C, 0xC0, 0xB5, 0xD1,
    0x42, 0x29, 0xCB, 0x38, 0x50, 0x0A, 0xD9, 0x1B,
    0x66, 0x6F, 0xEF, 0x7E, 0x74, 0x4C, 0xFD, 0x5D,
    0x8B, 0xB5, 0x02, 0xA4, 0x99, 0x96, 0x10, 0x87,
    0xAF, 0xF3, 0x26, 0xE2, 0xBD, 0xD0, 0x34, 0xC1,
    0xC3, 0x39, 0x4A, 0x28, 0xD1, 0x1A, 0x58, 0x0B,
    0xE7, 0x7F, 0x6E, 0x6E, 0xF5, 0x5C, 0x7C, 0x4D,
    0x0C, 0xC6, 0x85, 0xD7, 0x1E, 0xE5, 0x97, 0xF4,
    0x28, 0x80, 0xA1, 0x91, 0x3A, 0xA3, 0xB3, 0xB2,
    0x44, 0x4A, 0xCD, 0x5B, 0x56, 0x69, 0xDF, 0x78,
    0x60, 0x0C, 0xE9, 0x1D, 0x72, 0x2F, 0xFB, 0x3E,
    0x8D, 0xD6, 0x04, 0xC7, 0x9F, 0xF5, 0x16, 0xE4,
    0xA9, 0x90, 0x20, 0x81, 0xBB, 0xB3, 0x32, 0xA2,
    0xC5, 0x5A, 0x4C, 0x4B, 0xD7, 0x79, 0x5E, 0x68,
    0xE1, 0x1C, 0x68, 0x0D, 0xF3, 0x3F, 0x7A, 0x2E,
    0x0E, 0xE7, 0x87, 0xF6, 0x1C, 0xC4, 0x95, 0xD5,
    0x2A, 0xA1, 0xA3, 0xB0, 0x38, 0x82, 0xB1, 0x93,
    0x46, 0x6B, 0xCF, 0x7A, 0x54, 0x48, 0xDD, 0x59,
    0x62, 0x2D, 0xEB, 0x3C, 0x70, 0x0E, 0xF9, 0x1F,
    0x8F, 0xF7, 0x06, 0xE6, 0x9D, 0xD4, 0x14, 0xC5,
    0xAB, 0xB1, 0x22, 0xA0, 0xB9, 0x92, 0x30, 0x83,
    0xC7, 0x7B, 0x4E, 0x6A, 0xD5, 0x58, 0x5C, 0x49,
    0xE3, 0x3D, 0x6A, 0x2C, 0xF1, 0x1E, 0x78, 0x0F
};

static uint16_t get_crc16_sum(const uint8_t* data, int len)
{
    uint8_t c0 = 0, c1 = 0;
    while (len--) {
        uint8_t y0 = (crc_table[2 * (*data)] ^ c1) & 0xFF;
        uint8_t y1 =  crc_table[2 * (*data) + 1]          & 0xFF;
        uint8_t z0 =  crc_table[2 * c0]                   & 0xFF;
        uint8_t z1 =  crc_table[2 * c0 + 1]               & 0xFF;
        c0 = (y0 ^ z0) & 0xFF;
        c1 = (y1 ^ z1) & 0xFF;
        ++data;
    }
    return static_cast<uint16_t>(c0 | (c1 << 8));
}

Q_INVOKABLE void QGroundControlQmlGlobal::udpDataEmulate(int senderId,
                                                         double latitude,
                                                         double longitude,
                                                         float pitchDeg,
                                                         float rollDeg,
                                                         float yawDeg,
                                                         float airSpeed,
                                                         float groundSpeed,
                                                         bool idValid)
{
    static int _yawDeg = 0;
    _yawDeg++;
    if(_yawDeg >= 360) {
        _yawDeg = 0;
    }

    // --- 每次偏移 1~5 米 ---
    double latMetersOffset = QRandomGenerator::global()->bounded(11) - 5; // [-5, +5] 闭区间
    double lonMetersOffset = QRandomGenerator::global()->bounded(11) - 5;

    // 地球纬度/经度单位换算
    double latOffset = latMetersOffset / 111000.0;
    double lonOffset = lonMetersOffset / (111000.0 * std::cos(latitude * M_PI / 180.0));

    latitude += latOffset;
    longitude += lonOffset;

    int altitude = static_cast<int>(100 + std::sin(QDateTime::currentMSecsSinceEpoch() / 1000.0) * 5); // 模拟高度
    emit udpDataReceived(senderId, pitchDeg, rollDeg, _yawDeg,
                         latitude, longitude, altitude,
                         airSpeed, groundSpeed, idValid);



    // ------------- 模拟更新经纬度与轨迹 -------------
    QGeoCoordinate coord(latitude, longitude);
    emit customCoordinateChanged(senderId, coord, _yawDeg);

    positionChanged(senderId, coord);
}

void QGroundControlQmlGlobal::receiveUdpBytes(QByteArray b)
{
    _customBuffer.append(b);

    constexpr int     kFrameLen   = sizeof(FlightDataPacket);   // 应为128字节
    constexpr quint16 kSyncCode  = 0xEB90;

    while (_customBuffer.size() >= kFrameLen) {
        // 1. 寻找同步头
        int syncIdx = -1;
        for (int i = 0; i <= _customBuffer.size() - 2; ++i) {
             uint16_t val = static_cast<uint8_t>(_customBuffer[i]) << 8 |
                            static_cast<uint8_t>(_customBuffer[i + 1]);
             if (val == kSyncCode) {
                syncIdx = i;
                break;
             }
        }

        if (syncIdx < 0) {
             _customBuffer.remove(0, _customBuffer.size() - 1);
             return;
        }
        if (_customBuffer.size() - syncIdx < kFrameLen)
             return; // 数据不够一帧

        // 2. 拷贝该帧
        QByteArray oneFrame = _customBuffer.mid(syncIdx, kFrameLen);
        const uint8_t* raw = reinterpret_cast<const uint8_t*>(oneFrame.constData());

        // 3. CRC 校验
        uint16_t crcCalc = get_crc16_sum(raw, kFrameLen - 2);
        uint16_t crcRecv = static_cast<uint8_t>(oneFrame[126]) |
                           (static_cast<uint8_t>(oneFrame[127]) << 8);

        if (crcCalc != crcRecv) {
             qWarning() << "[巡飞数据] CRC 校验失败"
                        << "recv:" << QString("0x%1").arg(crcRecv, 4, 16, QLatin1Char('0'))
                        << "calc:" << QString("0x%1").arg(crcCalc, 4, 16, QLatin1Char('0'));
             _customBuffer.remove(0, syncIdx + kFrameLen);
             continue;
        }

        // 4. 解析结构体
        FlightDataPacket pkt;
        memcpy(&pkt, raw, sizeof(pkt));

        // 5. 识别码校验
        bool idValid = (pkt.id1 == 0x24 && pkt.id2 == 0x51 &&
                        pkt.id3 == 0x59 && pkt.id4 == 0x4A);

        // 6. 打印巡飞数据
        qDebug().noquote() << "\n==================== [巡飞数据] ====================";
        qDebug().noquote() << QString("1.  同步码         : 0x%1").arg(pkt.sync_code, 4, 16, QLatin1Char('0')).toUpper();
        qDebug().noquote() << QString("2.  报文字节数     : %1").arg(pkt.length);
        qDebug().noquote() << QString("3.  发送方节点号   : %1").arg(pkt.sender_id);
        qDebug().noquote() << QString("4.  接收方节点号   : %1").arg(pkt.receiver_id);
        qDebug().noquote() << QString("5.  帧类别         : 0x%1").arg(pkt.frame_type, 2, 16, QLatin1Char('0')).toUpper();
        qDebug().noquote() << QString("6.  指令ID         : 0x%1").arg(pkt.command_id, 2, 16, QLatin1Char('0')).toUpper();
        qDebug().noquote() << QString("7.  帧计数         : %1").arg(pkt.frame_count);
        qDebug().noquote() << QString("8.  预留           : [7字节，略]");

        qDebug().noquote() << QString("9.  俯仰 (Pitch)   : %1°").arg(pkt.pitch * 0.01f, 0, 'f', 2);
        qDebug().noquote() << QString("10. 滚转 (Roll)    : %1°").arg(pkt.roll * 0.01f, 0, 'f', 2);
        qDebug().noquote() << QString("11. 偏航 (Yaw)     : %1°").arg(pkt.yaw * 0.01f, 0, 'f', 2);

        qDebug().noquote() << QString("12. 预留           : [12字节，略]");
        qDebug().noquote() << QString("13. 飞机纬度       : %1°").arg(pkt.latitude / 1e7, 0, 'f', 7);
        qDebug().noquote() << QString("14. 飞机经度       : %1°").arg(pkt.longitude / 1e7, 0, 'f', 7);
        qDebug().noquote() << QString("15. 飞机高度       : %1 m").arg(pkt.altitude);

        qDebug().noquote() << QString("16. 预留           : [32字节，略]");
        qDebug().noquote() << QString("17. 识别码[1~4]     : 0x%1 0x%2 0x%3 0x%4")
                             .arg(pkt.id1, 2, 16, QLatin1Char('0'))
                             .arg(pkt.id2, 2, 16, QLatin1Char('0'))
                             .arg(pkt.id3, 2, 16, QLatin1Char('0'))
                             .arg(pkt.id4, 2, 16, QLatin1Char('0')).toUpper();
        qDebug().noquote() << QString(" - (17~20序号 [0x24 0x51 0x59 0x4A])校验: %1").arg(idValid ? "通过" : "失败");

        qDebug().noquote() << QString("21. 预留           : [14字节，略]");

        if (idValid) {
            qDebug().noquote() << QString("22. 空速 (m/s)     : %1").arg(pkt.air_speed, 0, 'f', 2);
            qDebug().noquote() << QString("23. 地速 (m/s)     : %1").arg(pkt.ground_speed, 0, 'f', 2);
        } else {
            qDebug().noquote() << "22. 空速 (m/s)     : -- (识别码错误)";
            qDebug().noquote() << "23. 地速 (m/s)     : -- (识别码错误)";
        }

        qDebug().noquote() << QString("24. 预留           : [25字节，略]");
        qDebug().noquote() << QString("25. CRC 校验       : 通过");

        // ------------- 更新 Qml 界面 -------------
        emit udpDataReceived(
            pkt.sender_id,
            pkt.pitch * 0.01f,
            pkt.roll * 0.01f,
            pkt.yaw * 0.01f,
            pkt.latitude / 1e7,
            pkt.longitude / 1e7,
            pkt.altitude,
            pkt.air_speed,
            pkt.ground_speed,
            idValid
            );

        // 清除已处理数据
        _customBuffer.remove(0, syncIdx + kFrameLen);

        // ------------- 更新经纬度与轨迹 -------------
        QGeoCoordinate coord(pkt.latitude / 1e7, pkt.longitude / 1e7);

        // 检查经纬度是否有效
        bool isValidLat = (coord.latitude() >= -90.0 && coord.latitude() <= 90.0 && !qFuzzyIsNull(coord.latitude()));
        bool isValidLon = (coord.longitude() >= -180.0 && coord.longitude() <= 180.0  && !qFuzzyIsNull(coord.longitude()));
        if (isValidLat && isValidLon) {
            float heading = pkt.yaw * 0.01f; // 假设你的 yaw 字段单位是 0.01°
            emit customCoordinateChanged(pkt.sender_id, coord, heading);
        } else {
            qWarning() << " Error 巡飞设备经纬度数据异常错误 lat=" << coord.latitude() << " lon=" << coord.latitude();
        }

        // 判断与上一个经纬度距离再更新轨迹
        positionChanged(pkt.sender_id, coord);
    }
}

void QGroundControlQmlGlobal::positionChanged(int id, QGeoCoordinate coordinate)
{
    if (!coordinate.isValid()) {
        qWarning() << " ***** [positionChanged] Invalid coordinate, ignored.";
        return;
    }

    QGeoCoordinate _lastPoint = _lastPointMap.value(id);
    if (_lastPoint.isValid()) {
        double distance = _lastPoint.distanceTo(coordinate);
        qDebug() << QString("[巡飞设备轨迹绘制] 与上一个点距离: %1 m").arg(distance, 0, 'f', 2);

        constexpr double maxJumpDistance = 1000.0;
        if (distance > maxJumpDistance) {
            qWarning() << "[巡飞设备轨迹绘制] 坐标跳动距离太大:" << distance << "m, 丢弃";
            return;
        }

        if (distance > _distanceTolerance) {
            _lastPointMap[id] = coordinate;
            //_points.append(QVariant::fromValue(coordinate));
            emit customPointChanged(id, coordinate); // 通知前端或其他模块新增轨迹点
        }  else {
            qWarning() << QString("[巡飞设备轨迹绘制] 距离小于阈值 %1 m，不追加点").arg(_distanceTolerance, 0, 'f', 2);
        }
    } else {
        // 首个坐标点，直接更新界面
        qDebug()<< "[巡飞设备轨迹绘制] 第一个有效点，直接追加";
        _lastPointMap[id] = coordinate;
        //_points.append(QVariant::fromValue(coordinate));
        emit customPointChanged(id, coordinate);
    }
}

void QGroundControlQmlGlobal::setToolbox(QGCToolbox* toolbox)
{
    QGCTool::setToolbox(toolbox);

    _linkManager            = toolbox->linkManager();
    _multiVehicleManager    = toolbox->multiVehicleManager();
    _mapEngineManager       = toolbox->mapEngineManager();
    _qgcPositionManager     = toolbox->qgcPositionManager();
    _missionCommandTree     = toolbox->missionCommandTree();
    _videoManager           = toolbox->videoManager();
    _mavlinkLogManager      = toolbox->mavlinkLogManager();
    _corePlugin             = toolbox->corePlugin();
    _firmwarePluginManager  = toolbox->firmwarePluginManager();
    _settingsManager        = toolbox->settingsManager();
    _gpsRtkFactGroup        = qgcApp()->gpsRtkFactGroup();
    _adsbVehicleManager     = toolbox->adsbVehicleManager();
    _globalPalette          = new QGCPalette(this);
#if defined(QGC_ENABLE_PAIRING)
    _pairingManager         = toolbox->pairingManager();
#endif
#if defined(QGC_GST_TAISYNC_ENABLED)
    _taisyncManager         = toolbox->taisyncManager();
#endif
#if defined(QGC_GST_MICROHARD_ENABLED)
    _microhardManager       = toolbox->microhardManager();
#endif
}

void QGroundControlQmlGlobal::saveGlobalSetting (const QString& key, const QString& value)
{
    QSettings settings;
    settings.beginGroup(kQmlGlobalKeyName);
    settings.setValue(key, value);
}

QString QGroundControlQmlGlobal::loadGlobalSetting (const QString& key, const QString& defaultValue)
{
    QSettings settings;
    settings.beginGroup(kQmlGlobalKeyName);
    return settings.value(key, defaultValue).toString();
}

void QGroundControlQmlGlobal::saveBoolGlobalSetting (const QString& key, bool value)
{
    QSettings settings;
    settings.beginGroup(kQmlGlobalKeyName);
    settings.setValue(key, value);
}

bool QGroundControlQmlGlobal::loadBoolGlobalSetting (const QString& key, bool defaultValue)
{
    QSettings settings;
    settings.beginGroup(kQmlGlobalKeyName);
    return settings.value(key, defaultValue).toBool();
}

void QGroundControlQmlGlobal::startPX4MockLink(bool sendStatusText)
{
#ifdef QT_DEBUG
    MockLink::startPX4MockLink(sendStatusText);
#else
    Q_UNUSED(sendStatusText);
#endif
}

void QGroundControlQmlGlobal::startGenericMockLink(bool sendStatusText)
{
#ifdef QT_DEBUG
    MockLink::startGenericMockLink(sendStatusText);
#else
    Q_UNUSED(sendStatusText);
#endif
}

void QGroundControlQmlGlobal::startAPMArduCopterMockLink(bool sendStatusText)
{
#ifdef QT_DEBUG
    MockLink::startAPMArduCopterMockLink(sendStatusText);
#else
    Q_UNUSED(sendStatusText);
#endif
}

void QGroundControlQmlGlobal::startAPMArduPlaneMockLink(bool sendStatusText)
{
#ifdef QT_DEBUG
    MockLink::startAPMArduPlaneMockLink(sendStatusText);
#else
    Q_UNUSED(sendStatusText);
#endif
}

void QGroundControlQmlGlobal::startAPMArduSubMockLink(bool sendStatusText)
{
#ifdef QT_DEBUG
    MockLink::startAPMArduSubMockLink(sendStatusText);
#else
    Q_UNUSED(sendStatusText);
#endif
}

void QGroundControlQmlGlobal::startAPMArduRoverMockLink(bool sendStatusText)
{
#ifdef QT_DEBUG
    MockLink::startAPMArduRoverMockLink(sendStatusText);
#else
    Q_UNUSED(sendStatusText);
#endif
}

void QGroundControlQmlGlobal::stopOneMockLink(void)
{
#ifdef QT_DEBUG
    QList<SharedLinkInterfacePtr> sharedLinks = _toolbox->linkManager()->links();

    for (int i=0; i<sharedLinks.count(); i++) {
        LinkInterface* link = sharedLinks[i].get();
        MockLink* mockLink = qobject_cast<MockLink*>(link);
        if (mockLink) {
            mockLink->disconnect();
            return;
        }
    }
#endif
}

void QGroundControlQmlGlobal::setIsVersionCheckEnabled(bool enable)
{
    qgcApp()->toolbox()->mavlinkProtocol()->enableVersionCheck(enable);
    emit isVersionCheckEnabledChanged(enable);
}

void QGroundControlQmlGlobal::setMavlinkSystemID(int id)
{
    qgcApp()->toolbox()->mavlinkProtocol()->setSystemId(id);
    emit mavlinkSystemIDChanged(id);
}

bool QGroundControlQmlGlobal::singleFirmwareSupport(void)
{
    return _firmwarePluginManager->supportedFirmwareClasses().count() == 1;
}

bool QGroundControlQmlGlobal::singleVehicleSupport(void)
{
    if (singleFirmwareSupport()) {
        return _firmwarePluginManager->supportedVehicleClasses(_firmwarePluginManager->supportedFirmwareClasses()[0]).count() == 1;
    }

    return false;
}

bool QGroundControlQmlGlobal::px4ProFirmwareSupported()
{
    return _firmwarePluginManager->supportedFirmwareClasses().contains(QGCMAVLink::FirmwareClassPX4);
}

bool QGroundControlQmlGlobal::apmFirmwareSupported()
{
    return _firmwarePluginManager->supportedFirmwareClasses().contains(QGCMAVLink::FirmwareClassArduPilot);
}

bool QGroundControlQmlGlobal::linesIntersect(QPointF line1A, QPointF line1B, QPointF line2A, QPointF line2B)
{
    QPointF intersectPoint;

    auto intersect = QLineF(line1A, line1B).intersects(QLineF(line2A, line2B), &intersectPoint);

    return  intersect == QLineF::BoundedIntersection &&
            intersectPoint != line1A && intersectPoint != line1B;
}

void QGroundControlQmlGlobal::setSkipSetupPage(bool skip)
{
    if(_skipSetupPage != skip) {
        _skipSetupPage = skip;
        emit skipSetupPageChanged();
    }
}

void QGroundControlQmlGlobal::setFlightMapPosition(QGeoCoordinate& coordinate)
{
    if (coordinate != flightMapPosition()) {
        _coord.setLatitude(coordinate.latitude());
        _coord.setLongitude(coordinate.longitude());
        emit flightMapPositionChanged(coordinate);
    }
}

void QGroundControlQmlGlobal::setFlightMapZoom(double zoom)
{
    if (zoom != flightMapZoom()) {
        _zoom = zoom;
        emit flightMapZoomChanged(zoom);
    }
}

QString QGroundControlQmlGlobal::qgcVersion(void) const
{
    QString versionStr = qgcApp()->applicationVersion();
#ifdef __androidArm32__
    versionStr += QStringLiteral(" %1").arg(tr("32 bit"));
#elif __androidArm64__
    versionStr += QStringLiteral(" %1").arg(tr("64 bit"));
#endif
    return versionStr;
}

QString QGroundControlQmlGlobal::altitudeModeExtraUnits(AltMode altMode)
{
    switch (altMode) {
    case AltitudeModeNone:
        return QString();
    case AltitudeModeRelative:
        // Showing (Rel) all the time ends up being too noisy
        return QString();
    case AltitudeModeAbsolute:
        return tr("(AMSL)");
    case AltitudeModeCalcAboveTerrain:
        return tr("(CalcT)");
    case AltitudeModeTerrainFrame:
        return tr("(TerrF)");
    case AltitudeModeMixed:
        qWarning() << "Internal Error: QGroundControlQmlGlobal::altitudeModeExtraUnits called with altMode == AltitudeModeMixed";
        return QString();
    }

    // Should never get here but makes some compilers happy
    return QString();
}

QString QGroundControlQmlGlobal::altitudeModeShortDescription(AltMode altMode)
{
    switch (altMode) {
    case AltitudeModeNone:
        return QString();
    case AltitudeModeRelative:
        return tr("Relative To Launch");
    case AltitudeModeAbsolute:
        return tr("AMSL");
    case AltitudeModeCalcAboveTerrain:
        return tr("Calc Above Terrain");
    case AltitudeModeTerrainFrame:
        return tr("Terrain Frame");
    case AltitudeModeMixed:
        return tr("Mixed Modes");
    }

    // Should never get here but makes some compilers happy
    return QString();
}

// 工具函数：标准化字符串
inline std::string normalize_id(std::string s) {
    s.erase(std::remove_if(s.begin(), s.end(),
                           [](char c) { return !std::isalnum(static_cast<unsigned char>(c)); }), s.end());
    std::transform(s.begin(), s.end(), s.begin(), ::tolower);
    return s;
}

void QGroundControlQmlGlobal::convert_coordinate(double lat_deg, double lon_deg)
{
    double X, Y;
    int zone;
    double L0;
    gaussKruger_Project_CN(lat_deg, lon_deg, "wgs84", X, Y, zone, L0);    // 通过信号发出结果
}

void QGroundControlQmlGlobal::gaussKruger_Project_CN(double lat_deg, double lon_deg, const std::string& ellipsoid,
                                                     double& X_out, double& Y_out,int& zoneNo, double& centralLonDeg, int zoneWidth) {
    // 1) 椭球选择（默认 CGCS2000）
    EllipsoidParam param = ELLIPSOID_CGCS2000;
    std::string id = normalize_id(ellipsoid);
    if (id == "beijing54" || id == "bj54") param = ELLIPSOID_BJ54;
    else if (id == "xian80" || id == "xa80") param = ELLIPSOID_XA80;
    else if (id == "wgs84") param = ELLIPSOID_WGS84;
    else if (id == "cgcs2000" || id == "cgcs00") param = ELLIPSOID_CGCS2000;

    const double a = param.a;
    const double f = param.f;
    const double e2 = 2.0*f - f * f;          // 第一偏心率平方
    const double ep2 = e2 / (1.0 - e2);       // 第二偏心率平方

    // 2) 自动分带与中央经线
    if (zoneWidth == 3) {
        zoneNo = static_cast<int>(std::floor((lon_deg + 1.5) / 3.0));
        centralLonDeg = zoneNo * 3.0;
    }
    else { // 6度带
        zoneNo = static_cast<int>(std::floor(lon_deg / 6.0)) + 1;
        centralLonDeg = zoneNo * 6.0 - 3.0;
    }

    // 3) 角度→弧度
    const double B = lat_deg * PI / 180.0;
    const double L = lon_deg * PI / 180.0;
    const double L0 = centralLonDeg * PI / 180.0;
    const double l = (L - L0);

    // 4) 基本量
    const double sinB = std::sin(B), cosB = std::cos(B), tanB = std::tan(B);
    const double N = a / std::sqrt(1.0 - e2 * sinB * sinB);
    const double T = tanB * tanB;
    const double C = ep2 * cosB * cosB;
    const double A = l * cosB;

    // 5) 子午线弧长（到 6 次项）
    const double e4 = e2 * e2, e6 = e4 * e2;
    const double M = a * (
                         (1.0 - e2 / 4.0 - 3.0*e4 / 64.0 - 5.0*e6 / 256.0) * B
                         - (3.0*e2 / 8.0 + 3.0*e4 / 32.0 + 45.0*e6 / 1024.0) * std::sin(2.0*B)
                         + (15.0*e4 / 256.0 + 45.0*e6 / 1024.0) * std::sin(4.0*B)
                         - (35.0*e6 / 3072.0) * std::sin(6.0*B)
                         );

    // 6) 带内坐标（未加带号/假东移）
    const double x_east = N * (A
                               + (1.0 - T + C) * std::pow(A, 3) / 6.0
                               + (5.0 - 18.0*T + T * T + 72.0*C - 58.0*ep2) * std::pow(A, 5) / 120.0);

    const double y_north = M + N * tanB * (A*A / 2.0
                                           + (5.0 - T + 9.0*C + 4.0*C*C) * std::pow(A, 4) / 24.0
                                           + (61.0 - 58.0*T + T * T + 600.0*C - 330.0*ep2) * std::pow(A, 6) / 720.0);

    // 7) 输出：X=北向；Y=带号×1e6 + 500000 + 带内东向
    const double falseEasting = 500000.0;
    X_out = y_north;
    Y_out = zoneNo * 1000000.0 + falseEasting + x_east;

    // 更新界面
    emit gaussConverted(X_out, Y_out, zoneNo);
}
