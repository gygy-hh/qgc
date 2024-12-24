import QtQuick 2.3
import QtQuick.Controls 2.4
import QtQuick.Layouts 1.1
import QtQuick.Dialogs 1.0
import Qt.labs.settings 1.0
import QtQuick.Controls.Material 2.12
import QGroundControl                           1.0
import QGroundControl.ScreenTools               1.0
import QGroundControl.Controls                  1.0
import QGroundControl.CustomControls            1.0
import QGroundControl.IndustrialControls 1.0
import QGroundControl.FactControls  1.0
import QGroundControl.FactSystem    1.0

Rectangle {
    id: control
    property var  vehicle : QGroundControl.multiVehicleManager.activeVehicle
    property bool isRecord: false
    property bool zoomflag: false
    property bool trceFlag :QGroundControl.settingsManager.flyViewSettings.cameraTrceFlagEnable.rawValue
    property bool localRecord: false
    color:  qgcPal.background
    radius:5
    width: root.width
    height:  Math.min(mainWindow.height - y - 140 ,root.height)

    property Fact  _seekerAutoFind: controller.getParameterFact(-1, "SEEKER_AUTO_FIND",false)
    property Fact  _fwSeekerPErr :  controller.getParameterFact(-1, "FW_SEEKER_P_ERR",false)
    property Fact  _fwSeekerYErr:   controller.getParameterFact(-1, "FW_SEEKER_Y_ERR",false)

    FactPanelController {
        id:         controller
    }

    Timer {
        running: true
        interval: 150
        repeat: true
        onTriggered: {
            if(vehicle) {
                if(joystick.xAxis || joystick.yAxis)
                {
                    vehicle.setCameraPodControl(4,joystick.xAxis,joystick.yAxis)
                }
                if(joystick.stopFlag){
                    vehicle.setCameraPodControl(5,0,0)
                    joystick.stopFlag = false
                }
            }
        }
    }
    QGCFlickable {
        anchors.fill:   parent
        contentWidth:   root.width
        contentHeight:  root.height
        SettingsGroupLayout{
            id:root
            showDividers:false
            Row {
                spacing:ScreenTools.defaultFontPixelHeight
                height: ScreenTools.implicitButtonHeight

                QGCLabel {
                    text:qsTr("Vechicle:%1").arg(vehicle?vehicle.id:"-.-")
                    font.bold: true
                }


                IconButton {
                    imageSource: "/qmlimages/snapShot.svg"
                    width:height
                    height:parent.height
                    onClicked: {
                        globals.curVideoPlayer.snapshot()
                        vehicle.setCameraPodControl(33,0,0)
                    }
                }

                IconButton {
                    imageSource: "qrc:/qmlimages/video.svg"
                    width:height
                    height:parent.height
                    onClicked: {
                        if(!isRecord){
                            vehicle.setCameraPodControl(31,0,0)
                        }else {
                            vehicle.setCameraPodControl(32,0,0)
                        }
                        isRecord = !isRecord
                    }
                }

                IconButton {
                    imageSource: trceFlag?  "qrc:/qmlimages/lock.png" :"qrc:/qmlimages/unlock.png"
                    width:height
                    height:parent.height
                    onClicked: {
                        if(trceFlag){
                            vehicle.setCameraPodControl(21,0,0)
                        }
                        QGroundControl.settingsManager.flyViewSettings.cameraTrceFlagEnable.rawValue = !QGroundControl.settingsManager.flyViewSettings.cameraTrceFlagEnable.rawValue
                    }
                }

            }

            SettingsGroupLayout {
                showDividers:false
                LabelledLabel {
                    label:      qsTr("yaw:")
                    labelText:  vehicle?(Number(vehicle.cameraYaw.rawValue*57.3<0?vehicle.cameraYaw.rawValue*57.3+ 360:vehicle.cameraYaw.rawValue*57.3).toFixed(0)):"-.-"
                }

                LabelledLabel {
                    label:      qsTr("pitch:")
                    labelText:  vehicle?Number(vehicle.cameraPitch.rawValue.toFixed(3)*57.3).toFixed(1):"-.-"
                }

                LabelledLabel {
                    label:      qsTr("ptz_status:")
                    labelText:  {
                        if(vehicle)
                        {
                            if(vehicle.cameraPtzStatus.rawValue === 0)
                            {
                                return qsTr("normal")
                            }else if(vehicle.cameraPtzStatus.rawValue === 1)
                            {
                                return qsTr("arming")
                            }else if(vehicle.cameraPtzStatus.rawValue === 2)
                            {
                                return qsTr("search")
                            }else {
                                return qsTr("unknow")
                            }
                        }else {
                            return "-.-"
                        }

                    }
                }

                LabelledLabel {
                    label:      qsTr("trace_status:")
                    labelText:  {
                        if(vehicle) {
                            if(vehicle.cameraTraceStatus.rawValue === 0) {
                                return qsTr("untrce")
                            }else if(vehicle.cameraTraceStatus.rawValue === 1){
                                return qsTr("trce")
                            }else if(vehicle.cameraTraceStatus.rawValue === 2){
                                return qsTr("search")
                            }else {
                                return qsTr("unknow")
                            }
                        }else {
                            return "-.-"
                        }
                    }
                }

                LabelledLabel {
                    label:      qsTr("deviceid:")
                    labelText:  {
                        if(vehicle) {
                            if(vehicle.cameraDeviceId.rawValue === 1) {
                                return qsTr("XT")
                            }else if(vehicle.cameraDeviceId.rawValue === 2) {
                                return qsTr("YUNKE")
                            }else if(vehicle.cameraDeviceId.rawValue === 3){
                                return qsTr("TOPO")
                            }else if(vehicle.cameraDeviceId.rawValue === 4){
                                return qsTr("RY")
                            }else {
                                return qsTr("other")
                            }
                        }else {
                            return "-.-"
                        }
                    }
                }
            }

            // LabelledFactComboBox {
            //     label:              qsTr("Select target mode:")
            //     fact:                   _seekerAutoFind
            //     visible:                true
            // }
            LabelledComboBox {
                label:     qsTr("Select target mode:")
                model:     [qsTr("manual select"),qsTr("auto recognition")]

                // onActivated: (index) => {
                //     _seekerAutoFind.rawValue = comboBox.textAt(index)

                // }

                // Component.onCompleted: {
                //     var index = comboBox.find(_seekerAutoFind.rawValue)
                //     if (index < 0) index = 0
                //     comboBox.currentIndex = index
                // }

                Component.onCompleted: {
                    comboBox.currentIndex = _seekerAutoFind ? (_seekerAutoFind.rawValue > 0 ? 1 : 0) : 0
                }
                onActivated: {
                    if(_seekerAutoFind) {
                        _seekerAutoFind.rawValue = index > 0 ? 1 : 0
                    }
                }
            }

            LabelledFactSlider {
                Layout.fillWidth:       true
                label : qsTr("Pitch compensation amount:")
                fact:                  _fwSeekerPErr
                to:                     fact.max
                sliderPreferredWidth:    ScreenTools.defaultFontPixelWidth * 15
            }

            LabelledFactSlider {
                Layout.fillWidth:       true
                label : qsTr("Yaw compensation amount:")
                fact:                  _fwSeekerYErr
                to:                     fact.max
                sliderPreferredWidth:    ScreenTools.defaultFontPixelWidth * 15
            }

            // LabelledFactTextField {
            //     label:                qsTr("Pitch compensation amount:")
            //     fact:                   controller.getParameterFact(-1, "FW_SEEKER_P_ERR")
            //     visible:                true
            // }

            // LabelledFactTextField {
            //     label:                  qsTr("Yaw compensation amount:")
            //     fact:                   controller.getParameterFact(-1, "FW_SEEKER_Y_ERR")
            //     visible:                true
            // }


            SettingsGroupLayout{

                GridLayout {
                    columns: 3
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/forward-looking.svg"
                        text:qsTr("font")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(1,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/down-look.svg"
                        text:qsTr("down")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(2,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/gesturefollowing.svg"
                        text:qsTr("Ges_Follow")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(7,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/directionfollowing.svg"
                        text: qsTr("Dir-Follow")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(6,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/zoomOut.svg"
                        text:qsTr("zoomOut")
                        onPressed:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(11,0.03,0)
                            }
                        }

                        onReleased :{
                            if(vehicle) {
                                vehicle.setCameraPodControl(12,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/zoomIn.svg"
                        text:qsTr("zoomIn")
                        onPressed:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(10,0.03,0)
                            }
                        }
                        onReleased :{
                            if(vehicle) {
                                vehicle.setCameraPodControl(12,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/auto.svg"
                        text:qsTr("auto")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(37,1,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/manual.svg"
                        text:qsTr("manual")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(37,0,0)
                            }
                        }
                    }
                    HoverButton {
                        Layout.fillHeight:  true
                        Layout.fillWidth: true
                        width:45
                        height:45
                        imageSource: "qrc:/qmlimages/reset.svg"
                        text:qsTr("reset")
                        onTrigger:{
                            if(vehicle) {
                                vehicle.setCameraPodControl(40,0,0)
                            }
                        }
                    }
                }
            }

            VideoJoystick {
                id:joystick
                Layout.alignment:Qt.AlignHCenter
                width:                  120
                height:                 120
                imageHeight:            30
                onUpClicked: {
                    vehicle.setCameraPodControl(4,0,0.5)
                }

                onDownClicked: {
                    vehicle.setCameraPodControl(4,0,-0.5)
                }

                onLeftClicked: {
                    vehicle.setCameraPodControl(4,-0.5,0)
                }
                onRightClicked: {
                    vehicle.setCameraPodControl(4,0.5,0)
                }

                onStopClicked: {
                    vehicle.setCameraPodControl(5,0,0)
                }
            }
            // }//row
        }
    }
}
