import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Layouts 1.15
import QtQuick.Dialogs 1.3
import QtPositioning 5.15

import QGroundControl               1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.Vehicle       1.0
import QGroundControl.FlightMap     1.0

Item {
    id: root
    property real   _margin:            ScreenTools.defaultFontPixelWidth / 2
    property real   _idItemHeight:      ScreenTools.defaultFontPixelHeight * 3
    property real   _valueHeight:       ScreenTools.defaultFontPixelHeight * 1.3

    property color _bgColor: Qt.rgba(0, 0, 0, 0.8)//"#cc262626"
    property color _labelBorderColor:  "#80000000"  // 半透明黑色描边

    QGCPalette { id: qgcPal }

    property var lastValidMap: ({})  // key: senderId -> { airSpeed, groundSpeed }


    // 模拟UDP数据查看界面效果
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: {
            let t = Date.now() / 1000

            // 模拟 senderId 7
            QGroundControl.udpDataEmulate(7, 27.77, 113.20,
                                          10 + Math.sin(t) * 5, -15 + Math.cos(t) * 3, 45 + Math.sin(t),
                                          12.3, 15.7, true)

            // 模拟 senderId 8（偶尔发错）
            let valid = Math.random() > 0.2
            QGroundControl.udpDataEmulate(8, 27.79, 113.23,
                                          5, -5, 60, valid ? 20.1 : -1e30, valid ? 25.5 : -1e30, valid)
        }
    }


    property int modelCount: customDeviceModel.count
    onModelCountChanged: {
        if(modelCount > 0) {
            console.log(" -------------- 发现UDP设备 -------------- ")
            root.visible = true
        } else {
            console.log(" -------------- 所有UDP设备已断开 -------------- ")
            root.visible = false
        }
    }

    ListModel {
        id: customDeviceModel
        Component.onCompleted: {
            globals.udpDeviceModelObject = this
        }
    }

    Connections {
        target: QGroundControl
        onUdpDataReceived: {
            /*
            if (!idValid) {
                console.warn("注意：17~20序号 [0x24 0x51 0x59 0x4A]) 校验未通过");
            }

            // 识别码通过，处理数据
            console.log("UDP设备ID:", senderId,
                        "Pitch:", pitchDeg.toFixed(3),
                        "Roll:", rollDeg.toFixed(3),
                        "Yaw:", yawDeg.toFixed(3),
                        "Lat:", latitude.toFixed(7),
                        "Lon:", longitude.toFixed(7),
                        "Alt:", altitude.toFixed(3),
                        "AirSpeed:", idValid ? airSpeed.toFixed(3) : "NAN",
                        "GroundSpeed:", idValid ? groundSpeed.toFixed(3) : "NAN")
            */

            // 初始化设备缓存（如果没有）
            if (!lastValidMap.hasOwnProperty(senderId)) {
                lastValidMap[senderId] = {
                    airSpeed: 0,
                    groundSpeed: 0
                }
            }

            // 判断当前数据是否通过校验
            let airSpeedFinal = idValid ? airSpeed : lastValidMap[senderId].airSpeed
            let groundSpeedFinal = idValid ? groundSpeed : lastValidMap[senderId].groundSpeed

            // 更新缓存（仅当当前数据合法）
            if (idValid) {
                lastValidMap[senderId].airSpeed = airSpeed
                lastValidMap[senderId].groundSpeed = groundSpeed
            } else {
                console.warn("Warning: senderId=", senderId,
                             "校验失败，使用缓存 空速:", airSpeedFinal, "地速:", groundSpeedFinal)
            }

            // 构造新数据包
            let newData = {
                senderId: senderId,
                pitch: pitchDeg,
                roll: rollDeg,
                yaw: yawDeg,
                latitude: latitude,
                longitude: longitude,
                altitude: altitude,
                airSpeed: airSpeedFinal,
                groundSpeed: groundSpeedFinal,
                idValid: idValid
            }

            // 更新 ListModel
            let index = -1
            for (let i = 0; i < customDeviceModel.count; i++) {
                if (customDeviceModel.get(i).senderId === senderId) {
                    index = i
                    break
                }
            }

            if (index >= 0) {
                customDeviceModel.set(index, newData)
            } else {
                customDeviceModel.append(newData)
            }
        }
    }

    QGCListView {
        id:                 missionItemEditorListView
        anchors.left:       parent.left
        anchors.right:      parent.right
        anchors.top:        parent.top
        anchors.bottom:     parent.bottom
        spacing:            _margin * 0.8
        orientation:        ListView.Vertical
        model:              customDeviceModel            // >> UDP 设备队列
        cacheBuffer:        _cacheBuffer < 0 ? 0 : _cacheBuffer
        clip:               true

        property real _cacheBuffer:     height * 2

        delegate: Rectangle {
            height: globals.dataPanelHeight //_column.height + _margin * 2
            width:  parent.width
            color: "#0d8050" //_bgColor //"#3C4650"
            radius: _margin
            Component.onCompleted: {
                /*
                console.log("UDP设备数据", "senderId:", model.senderId,
                            "lat:", model.latitude, "lon:", model.longitude,
                            "pitch:", model.pitch, "roll:", model.roll, "yaw:", model.yaw,
                            "airspeed:", model.airSpeed, "groundspeed:", model.groundSpeed,
                            "valid:", model.idValid)
                */
            }

            // ########### 左侧数据面板 ###########
            Item {
                width: parent.width - _rightItem.width
                height: parent.height

                Column {
                    id:                 _column
                    width:              parent.width - _margin * 2
                    spacing:            _margin * 1.5
                    anchors.horizontalCenter:      parent.horizontalCenter
                    //anchors.centerIn:   parent

                    // ID
                    Row {
                        width: parent.width
                        height: _perHeight //* 0.9
                        spacing: _margin * 2

                        Row {
                            id:                     _idRow
                            height:                 _idItemHeight
                            //spacing:                _margin
                            anchors.verticalCenter: parent.verticalCenter

                            Item {
                                width:                  height
                                height:                 parent.height * 0.8
                                anchors.verticalCenter: parent.verticalCenter
                                QGCColoredImage {
                                    color:              "white"
                                    source:             "/InstrumentValueIcons/CustomUdpDevice.svg"
                                    height:             parent.height * 0.7
                                    width:              height
                                    anchors.centerIn:   parent
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        var _coordinate = QtPositioning.coordinate(model.latitude, model.longitude)
                                        mainWindow.locateVehicle(_coordinate)
                                    }
                                }
                            }

                            // 设备ID
                            Rectangle {
                                width:                          _vehicleIdLabel.width + _margin * 5
                                height:                         _vehicleIdLabel.height + _margin * 1.5
                                color:                          "#ff8800"
                                radius:                         _margin
                                anchors.verticalCenter:         parent.verticalCenter

                                QGCLabel {
                                    id:                         _vehicleIdLabel
                                    text:                       (model.senderId !== undefined ? model.senderId : "--.--")
                                    anchors.centerIn:           parent
                                    color:                      "white"
                                    font.bold:                  true
                                    font.family:                ScreenTools.demiboldFontFamily
                                }
                            }
                        }

                        /*
                    QGCLabel {
                        id:                 _vehicleIdLabel
                        width:              ScreenTools.defaultFontPixelWidth * 10
                        text:               "ID: " + (model.senderId !== undefined ? model.senderId : "--.--")
                        font.pointSize:     ScreenTools.defaultFontPointSize * 1.5
                        font.bold:          true
                        color:              _valueColor
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    */

                        // 设备位置（经纬度）
                        Row {
                            height:             ScreenTools.defaultFontPixelHeight * 2
                            width:              parent.width - _idRow.width - parent.spacing
                            spacing:            _margin
                            anchors.verticalCenter: parent.verticalCenter

                            Item {
                                id:                 _positionItem
                                height:             parent.height
                                width:              _coordinateLabel.width

                                QGCLabel {
                                    id:             _coordinateLabel
                                    text: "地理坐标 (" +
                                          (model.latitude !== undefined ? model.latitude.toFixed(6) : "--") + ", " +
                                          (model.longitude !== undefined ? model.longitude.toFixed(6) : "--") + ", " +
                                          (model.altitude !== undefined ? model.altitude : "--") + ")"
                                    color:          "white"
                                    //anchors.left:   parent.left
                                    style:          Text.Outline
                                    styleColor:     _labelBorderColor
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }

                    Item {
                        width: parent.width
                        height: infoGrid.height //parent.height - _perHeight - parent.spacing

                        // 网格布局展示颜色方块
                        // 自适应网格布局
                        Flow {
                            id: infoGrid
                            //anchors.fill: parent
                            spacing: _margin * 4
                            width: parent.width

                            property int itemWidth:  ScreenTools.defaultFontPixelWidth * 10  // 每个方块的基础宽度

                            InfoItem {
                                label: "空速"
                                value: (model.airSpeed !== undefined ? model.airSpeed.toFixed(2) : "--.--") + " m/s"
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "地速"
                                value: (model.groundSpeed !== undefined ? model.groundSpeed.toFixed(2) : "--.--") + " m/s"
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "俯仰角度"
                                value: (model.pitch !== undefined ? model.pitch.toFixed(1) : "--.--") + "°"
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "航向角度"
                                value: (model.yaw !== undefined ? model.yaw.toFixed(1) : "--.--") + "°"
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "滚转角度"
                                value: (model.roll !== undefined ? model.roll.toFixed(1) : "--.--") + "°"
                                width: infoGrid.itemWidth
                            }
                        }

                        Item {
                            height: parent.height
                            width: parent.width - infoGrid.width
                            anchors.right: parent.right
                        }
                    }

                    Item {
                        height: 1
                        width: 1
                    }
                }
            }

            // ########### 右侧仪表盘 ###########
            Rectangle {
                id:     _rightItem
                height: parent.height
                width:  height / 2
                anchors.right: parent.right
                color: "transparent"

                Column {
                    anchors.centerIn: parent
                    height: parent.height
                    width: parent.width

                    Item {
                        height: parent.height / 2
                        width: height

                        CusCompassWidget {
                            headingValue:    model.yaw.toFixed(1)
                            size:            parent.width - _margin / 2
                            anchors.centerIn: parent
                        }
                    }

                    Item {
                        height: parent.height / 2
                        width: height

                        CusAttitudeWidget {
                            size:           parent.width - _margin / 2
                            headingValue:   model.yaw.toFixed(1)
                            rollValue:      model.roll.toFixed(1)
                            pitchValue:     model.pitch.toFixed(1)
                            anchors.centerIn: parent
                        }
                    }
                }
            }

        }
    } // QGCListView

    property real _perHeight: ScreenTools.defaultFontPixelHeight * 2.5
    property color _nameColor: "#f0f0f0"
    property color _valueColor: "#ffffff"
    component InfoItem: Column {
        property string label
        property string value

        spacing: _margin * 0.33
        width: ScreenTools.defaultFontPixelWidth * 8

        QGCLabel {
            text:           label
            font.pointSize: ScreenTools.defaultFontPointSize //* 0.9
            color:          _nameColor
            font.bold:      true
            //style:          Text.Outline
            //styleColor:     _labelBorderColor
        }

        QGCLabel {
            text:           value
            font.pointSize: ScreenTools.defaultFontPointSize * 1.2
            font.bold:      true
            color:          _valueColor
            style:          Text.Outline
            styleColor:     _labelBorderColor
        }
    }
} // Item
