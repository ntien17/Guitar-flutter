import 'microphone_input.dart';

MicrophoneInput createMicrophoneInput() => const UnavailableMicrophoneInput(
      'Chỉnh dây bằng microphone trên Web chưa được triển khai và kiểm thử. '
      'Hãy sử dụng Android khi tính năng chỉnh dây được phát hành.',
    );
