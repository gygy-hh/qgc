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

    property int modelCount: customDeviceModel.count
    onModelCountChanged: {
        if(modelCount > 0) {
            console.log(" -------------- 发现MQTT设备 -------------- ")
            root.visible = true
        } else {
            console.log(" -------------- 所有MQTT设备已断开 -------------- ")
            root.visible = false
        }
    }

    ListModel {
        id: customDeviceModel
        Component.onCompleted: {
            // 此对象未使用
            //globals.mqttDeviceModelObject = this
        }
    }

    Connections {
        target: QGroundControl.linkManager
        onMqttDataReceived: {
            // 构造新数据包
            let newData = {
                senderId: senderId,
                current_lat: current_lat,
                current_lng: current_lng,
                current_yaw: current_yaw,
                current_linear_speed: current_linear_speed,
                current_angle_speed: current_angle_speed,
                start_lat: start_lat,
                start_lng: start_lng,
                state: state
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
        model:              customDeviceModel            // >> Mqtt 设备队列
        cacheBuffer:        _cacheBuffer < 0 ? 0 : _cacheBuffer
        clip:               true

        property real _cacheBuffer:     height * 2

        delegate: Rectangle {
            height: globals.dataPanelHeight //_column.height + _margin * 2
            width:  parent.width
            color: "#2E414A" //_bgColor //"#3C4650"
            radius: _margin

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
                                    color:              "transparent"
                                    source:             "/qmlimages/Airframe/Rover"
                                    height:             parent.height * 0.7
                                    width:              height
                                    anchors.centerIn:   parent
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: {
                                        var _coordinate = QtPositioning.coordinate(model.current_lat, model.current_lng)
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
                                          (model.current_lat !== undefined ? model.current_lat.toFixed(6) : "--") + ", " +
                                          (model.current_lng !== undefined ? model.current_lng.toFixed(6) : "--") + ", "
                                          + "0)"
                                          // + (model.altitude !== undefined ? model.altitude : "--") + ")"
                                    color:          "white"
                                    font.bold:      true
                                    font.pointSize: ScreenTools.defaultFontPointSize * 1.2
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
                                label: "状态值"
                                value: model.state
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "起始点纬度"
                                value: (model.start_lat !== undefined ? model.start_lat.toFixed(6) : "--.--") + ""
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "起始点经度"
                                value: (model.start_lng !== undefined ? model.start_lng.toFixed(6) : "--.--") + ""
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "线速度"
                                value: (model.current_linear_speed !== undefined ? model.current_linear_speed.toFixed(2) : "--.--") + ""
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "角速度"
                                value: (model.current_angle_speed !== undefined ? model.current_angle_speed.toFixed(2) : "--.--") + ""
                                width: infoGrid.itemWidth
                            }

                            InfoItem {
                                label: "偏航角"
                                value: (model.current_yaw !== undefined ? model.current_yaw.toFixed(2) : "--.--") + "°"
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
                            headingValue:    model.current_yaw.toFixed(1)
                            size:            parent.width - _margin / 2
                            anchors.centerIn: parent
                        }
                    }

                    Item {
                        height: parent.height / 2
                        width: height
                        visible: false
                        CusAttitudeWidget {
                            size:           parent.width - _margin / 2
                            headingValue:   model.current_yaw.toFixed(1)
                            rollValue:      0//model.roll.toFixed(1)
                            pitchValue:     0//model.pitch.toFixed(1)
                            anchors.centerIn: parent
                        }
                    }
                }
            }

        }
    } // QGCListView

    property real _perHeight: ScreenTools.defaultFontPixelHeight * 2.5
    property color _nameColor: "#ffffff"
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
