/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include <inttypes.h>
#include <iostream>

#include <QDebug>
#include <QTime>
#include <QApplication>
#include <QSettings>
#include <QStandardPaths>
#include <QtEndian>
#include <QMetaType>
#include <QDir>
#include <QFileInfo>

#include "MAVLinkProtocol.h"
#include "UASInterface.h"
#include "UASInterface.h"
#include "UAS.h"
#include "LinkManager.h"
#include "QGCMAVLink.h"
#include "QGC.h"
#include "QGCApplication.h"
#include "QGCLoggingCategory.h"
#include "MultiVehicleManager.h"
#include "SettingsManager.h"

Q_DECLARE_METATYPE(mavlink_message_t)

QGC_LOGGING_CATEGORY(MAVLinkProtocolLog, "MAVLinkProtocolLog")

const char* MAVLinkProtocol::_tempLogFileTemplate   = "FlightDataXXXXXX";   ///< Template for temporary log file
const char* MAVLinkProtocol::_logFileExtension      = "mavlink";            ///< Extension for log files

/**
 * The default constructor will create a new MAVLink object sending heartbeats at
 * the MAVLINK_HEARTBEAT_DEFAULT_RATE to all connected links.
 */
MAVLinkProtocol::MAVLinkProtocol(QGCApplication* app, QGCToolbox* toolbox)
    : QGCTool(app, toolbox)
    , m_enable_version_check(true)
    , _message({})
    , _status({})
    , versionMismatchIgnore(false)
    , systemId(255)
    , _current_version(100)
    , _radio_version_mismatch_count(0)
    , _logSuspendError(false)
    , _logSuspendReplay(false)
    , _vehicleWasArmed(false)
    , _tempLogFile(QString("%2.%3").arg(_tempLogFileTemplate).arg(_logFileExtension))
    , _linkMgr(nullptr)
    , _multiVehicleManager(nullptr)
{
    memset(totalReceiveCounter, 0, sizeof(totalReceiveCounter));
    memset(totalLossCounter,    0, sizeof(totalLossCounter));
    memset(runningLossPercent,  0, sizeof(runningLossPercent));
    memset(firstMessage,        1, sizeof(firstMessage));
    memset(&_status,            0, sizeof(_status));
    memset(&_message,           0, sizeof(_message));
}

MAVLinkProtocol::~MAVLinkProtocol()
{
    storeSettings();
    _closeLogFile();
}

void MAVLinkProtocol::setVersion(unsigned version)
{
    QList<SharedLinkInterfacePtr> sharedLinks = _linkMgr->links();

    for (int i = 0; i < sharedLinks.length(); i++) {
        mavlink_status_t* mavlinkStatus = mavlink_get_channel_status(sharedLinks[i].get()->mavlinkChannel());

        // Set flags for version
        if (version < 200) {
            mavlinkStatus->flags |= MAVLINK_STATUS_FLAG_OUT_MAVLINK1;
        } else {
            mavlinkStatus->flags &= ~MAVLINK_STATUS_FLAG_OUT_MAVLINK1;
        }
    }

    _current_version = version;
}

void MAVLinkProtocol::setToolbox(QGCToolbox *toolbox)
{
   QGCTool::setToolbox(toolbox);

   _linkMgr =               _toolbox->linkManager();
   _multiVehicleManager =   _toolbox->multiVehicleManager();

   qRegisterMetaType<mavlink_message_t>("mavlink_message_t");

   loadSettings();

   // All the *Counter variables are not initialized here, as they should be initialized
   // on a per-link basis before those links are used. @see resetMetadataForLink().

   connect(this, &MAVLinkProtocol::protocolStatusMessage,   _app, &QGCApplication::criticalMessageBoxOnMainThread);
   connect(this, &MAVLinkProtocol::saveTelemetryLog,        _app, &QGCApplication::saveTelemetryLogOnMainThread);
   connect(this, &MAVLinkProtocol::checkTelemetrySavePath,  _app, &QGCApplication::checkTelemetrySavePathOnMainThread);

   connect(_multiVehicleManager, &MultiVehicleManager::vehicleAdded, this, &MAVLinkProtocol::_vehicleCountChanged);
   connect(_multiVehicleManager, &MultiVehicleManager::vehicleRemoved, this, &MAVLinkProtocol::_vehicleCountChanged);

   emit versionCheckChanged(m_enable_version_check);
}

void MAVLinkProtocol::loadSettings()
{
    // Load defaults from settings
    QSettings settings;
    settings.beginGroup("QGC_MAVLINK_PROTOCOL");
    enableVersionCheck(settings.value("VERSION_CHECK_ENABLED", m_enable_version_check).toBool());

    // Only set system id if it was valid
    int temp = settings.value("GCS_SYSTEM_ID", systemId).toInt();
    if (temp > 0 && temp < 256)
    {
        systemId = temp;
    }
}

void MAVLinkProtocol::storeSettings()
{
    // Store settings
    QSettings settings;
    settings.beginGroup("QGC_MAVLINK_PROTOCOL");
    settings.setValue("VERSION_CHECK_ENABLED", m_enable_version_check);
    settings.setValue("GCS_SYSTEM_ID", systemId);
    // Parameter interface settings
}

void MAVLinkProtocol::resetMetadataForLink(LinkInterface *link)
{
    int channel = link->mavlinkChannel();
    totalReceiveCounter[channel] = 0;
    totalLossCounter[channel]    = 0;
    runningLossPercent[channel]  = 0.0f;
    for(int i = 0; i < 256; i++) {
        firstMessage[channel][i] =  1;
    }
    link->setDecodedFirstMavlinkPacket(false);
}

/**
 * This method parses all outcoming bytes and log a MAVLink packet.
 * @param link The interface to read from
 * @see LinkInterface
 **/

void MAVLinkProtocol::logSentBytes(LinkInterface* link, QByteArray b){

    uint8_t bytes_time[sizeof(quint64)];

    Q_UNUSED(link);
    if (!_logSuspendError && !_logSuspendReplay && _tempLogFile.isOpen()) {

        quint64 time = static_cast<quint64>(QDateTime::currentMSecsSinceEpoch() * 1000);

        qToBigEndian(time,bytes_time);

        b.insert(0,QByteArray((const char*)bytes_time,sizeof(bytes_time)));

        int len = b.count();

        if(_tempLogFile.write(b) != len)
        {
            // If there's an error logging data, raise an alert and stop logging.
            emit protocolStatusMessage(tr("MAVLink Protocol"), tr("MAVLink Logging failed. Could not write to file %1, logging disabled.").arg(_tempLogFile.fileName()));
            _stopLogging();
            _logSuspendError = true;
        }
    }

}

const UINT8 crc_table[512] = {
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
uint16_t get_crc16_sum(uint8_t *dataptr, int len)
{
    extern const uint8_t crc_table[512]; // 放入 cpp 文件中
    int count = 0;
    uint8_t c0 = 0, c1 = 0, y0, y1, z0, z1;

    while (count < len) {
        y0 = (crc_table[2 * (*dataptr)] ^ c1) & 0x00FF;
        y1 = crc_table[2 * (*dataptr) + 1] & 0x00FF;
        z0 = crc_table[2 * c0] & 0x00FF;
        z1 = crc_table[2 * c0 + 1] & 0x00FF;
        c0 = (y0 ^ z0) & 0x00FF;
        c1 = (y1 ^ z1) & 0x00FF;
        dataptr++;
        count++;
    }
    return (c0 + c1 * 256);
}
/**
 * This method parses all incoming bytes and constructs a MAVLink packet.
 * It can handle multiple links in parallel, as each link has it's own buffer/
 * parsing state machine.
 * @param link The interface to read from
 * @see LinkInterface
 **/

void MAVLinkProtocol::receiveBytes(LinkInterface* link, QByteArray b)
{
    Q_UNUSED(link);
    _customBuffer.append(b);

    const int FRAME_TOTAL_LEN = 128;
    const quint16 SYNC_HEADER = 0xEB90;

    while (_customBuffer.size() >= FRAME_TOTAL_LEN) {
        // 查找同步头
        int syncIndex = -1;
        for (int i = 0; i <= _customBuffer.size() - 2; ++i) {
            quint16 val = static_cast<uint8_t>(_customBuffer[i]) << 8 |
                          static_cast<uint8_t>(_customBuffer[i + 1]);
            if (val == SYNC_HEADER) {
                syncIndex = i;
                break;
            }
        }

        if (syncIndex < 0) {
            _customBuffer.clear();  // 没找到头，清空缓冲区
            return;
        }

        if (_customBuffer.size() - syncIndex < FRAME_TOTAL_LEN) {
            return;  // 剩余数据不足一帧，等待更多数据
        }

        QByteArray oneFrame = _customBuffer.mid(syncIndex, FRAME_TOTAL_LEN);
        const uint8_t* dataPtr = reinterpret_cast<const uint8_t*>(oneFrame.constData());


        // 打印接收到的完整原始帧
        qDebug() << " ========================== [巡飞数据数据] ========================== ";
        QString hexStr;
        for (int i = 0; i < oneFrame.size(); ++i) {
            hexStr += QString("%1 ").arg(static_cast<uint8_t>(oneFrame[i]), 2, 16, QLatin1Char('0')).toUpper();
            if ((i + 1) % 16 == 0) hexStr += "\n";
        }
        qDebug().noquote() << hexStr;


        // CRC 校验
        uint16_t crcValue = get_crc16_sum((uint8_t*)dataPtr, 122);
        uint16_t crcRecv = static_cast<uint8_t>(oneFrame[126]) | (static_cast<uint8_t>(oneFrame[127]) << 8);

        if (crcValue == crcRecv) {
            FlightDataPacket packet;
            memcpy(&packet, dataPtr, sizeof(FlightDataPacket));

            // 识别码校验
            bool validId = (packet.id1 == 0x24 && packet.id2 == 0x51 && packet.id3 == 0x59 && packet.id4 == 0x4A);

            if (!validId) {
                qWarning() << "[巡飞数据] ID 校验失败" << QString("0x%1 0x%2 0x%3 0x%4")
                              .arg(packet.id1, 2, 16, QLatin1Char('0'))
                                                                .arg(packet.id2, 2, 16, QLatin1Char('0'))
                                                                .arg(packet.id3, 2, 16, QLatin1Char('0'))
                                                                .arg(packet.id4, 2, 16, QLatin1Char('0'));
            }

            // 打印所有字段（示例主要字段）
            qDebug() << "====== [巡飞数据解析成功] ======";
            qDebug() << "Sync:" << QString("0x%1").arg(packet.sync_code, 4, 16, QLatin1Char('0'))
                     << " Length:" << packet.length
                     << " Sender:" << packet.sender_id
                     << " Receiver:" << packet.receiver_id;
            qDebug() << "FrameType:" << packet.frame_type << " CmdID:" << packet.command_id
                     << " Count:" << packet.frame_count;
            qDebug() << "Pitch:" << packet.pitch * 0.01f
                     << " Roll:" << packet.roll * 0.01f
                     << " Yaw:" << packet.yaw * 0.01f;
            qDebug() << "Lat:" << packet.latitude / 1e7
                     << " Lon:" << packet.longitude / 1e7
                     << " Alt:" << packet.altitude;
            qDebug() << "AirSpeed:" << packet.air_speed
                     << " GroundSpeed:" << packet.ground_speed;
            qDebug() << "CRC校验成功";

            // 可选信号 emit，如 emit packetReceived(packet);

        } else {
            qWarning() << "[巡飞数据] CRC 校验失败"
                       << "接收:" << QString("0x%1").arg(crcRecv, 4, 16, QLatin1Char('0'))
                       << "计算:" << QString("0x%1").arg(crcValue, 4, 16, QLatin1Char('0'));
        }

        _customBuffer.remove(0, syncIndex + FRAME_TOTAL_LEN);
    }
}

/**
 * @return The name of this protocol
 **/
QString MAVLinkProtocol::getName()
{
    return tr("MAVLink protocol");
}

/** @return System id of this application */
int MAVLinkProtocol::getSystemId() const
{
    return systemId;
}

void MAVLinkProtocol::setSystemId(int id)
{
    systemId = id;
}

/** @return Component id of this application */
int MAVLinkProtocol::getComponentId()
{
    return MAV_COMP_ID_MISSIONPLANNER;
}

void MAVLinkProtocol::enableVersionCheck(bool enabled)
{
    m_enable_version_check = enabled;
    emit versionCheckChanged(enabled);
}

void MAVLinkProtocol::_vehicleCountChanged(void)
{
    int count = _multiVehicleManager->vehicles()->count();
    if (count == 0) {
        // Last vehicle is gone, close out logging
        _stopLogging();
        _radio_version_mismatch_count = 0;
    }
}

/// @brief Closes the log file if it is open
bool MAVLinkProtocol::_closeLogFile(void)
{
    if (_tempLogFile.isOpen()) {
        if (_tempLogFile.size() == 0) {
            // Don't save zero byte files
            _tempLogFile.remove();
            return false;
        } else {
            _tempLogFile.flush();
            _tempLogFile.close();
            return true;
        }
    }
    return false;
}

void MAVLinkProtocol::_startLogging(void)
{
    //-- Are we supposed to write logs?
    if (qgcApp()->runningUnitTests()) {
        return;
    }
    AppSettings* appSettings = _app->toolbox()->settingsManager()->appSettings();
    if(appSettings->disableAllPersistence()->rawValue().toBool()) {
        return;
    }
#ifdef __mobile__
    //-- Mobile build don't write to /tmp unless told to do so
    if (!appSettings->telemetrySave()->rawValue().toBool()) {
        return;
    }
#endif
    //-- Log is always written to a temp file. If later the user decides they want
    //   it, it's all there for them.
    if (!_tempLogFile.isOpen()) {
        if (!_logSuspendReplay) {
            if (!_tempLogFile.open()) {
                emit protocolStatusMessage(tr("MAVLink Protocol"), tr("Opening Flight Data file for writing failed. "
                                                                      "Unable to write to %1. Please choose a different file location.").arg(_tempLogFile.fileName()));
                _closeLogFile();
                _logSuspendError = true;
                return;
            }

            qCDebug(MAVLinkProtocolLog) << "Temp log" << _tempLogFile.fileName();
            emit checkTelemetrySavePath();

            _logSuspendError = false;
        }
    }
}

void MAVLinkProtocol::_stopLogging(void)
{
    if (_tempLogFile.isOpen()) {
        if (_closeLogFile()) {
            if ((_vehicleWasArmed || _app->toolbox()->settingsManager()->appSettings()->telemetrySaveNotArmed()->rawValue().toBool()) &&
                _app->toolbox()->settingsManager()->appSettings()->telemetrySave()->rawValue().toBool() &&
                !_app->toolbox()->settingsManager()->appSettings()->disableAllPersistence()->rawValue().toBool()) {
                emit saveTelemetryLog(_tempLogFile.fileName());
            } else {
                QFile::remove(_tempLogFile.fileName());
            }
        }
    }
    _vehicleWasArmed = false;
}

/// @brief Checks the temp directory for log files which may have been left there.
///         This could happen if QGC crashes without the temp log file being saved.
///         Give the user an option to save these orphaned files.
void MAVLinkProtocol::checkForLostLogFiles(void)
{
    QDir tempDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation));

    QString filter(QString("*.%1").arg(_logFileExtension));
    QFileInfoList fileInfoList = tempDir.entryInfoList(QStringList(filter), QDir::Files);
    //qDebug() << "Orphaned log file count" << fileInfoList.count();

    for(const QFileInfo& fileInfo: fileInfoList) {
        //qDebug() << "Orphaned log file" << fileInfo.filePath();
        if (fileInfo.size() == 0) {
            // Delete all zero length files
            QFile::remove(fileInfo.filePath());
            continue;
        }
        emit saveTelemetryLog(fileInfo.filePath());
    }
}

void MAVLinkProtocol::suspendLogForReplay(bool suspend)
{
    _logSuspendReplay = suspend;
}

void MAVLinkProtocol::deleteTempLogFiles(void)
{
    QDir tempDir(QStandardPaths::writableLocation(QStandardPaths::TempLocation));

    QString filter(QString("*.%1").arg(_logFileExtension));
    QFileInfoList fileInfoList = tempDir.entryInfoList(QStringList(filter), QDir::Files);

    for (const QFileInfo& fileInfo: fileInfoList) {
        QFile::remove(fileInfo.filePath());
    }
}

