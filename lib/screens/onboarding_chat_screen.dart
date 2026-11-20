import 'package:flutter/material.dart';
import '../models/user_profile.dart';
import '../services/gemini_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';

class ChatMessage {
  final bool isUser;
  final String text;
  final List<String> suggestions;
  final TravelerProfileSynthesis? profileResult;

  const ChatMessage({
    required this.isUser,
    required this.text,
    this.suggestions = const [],
    this.profileResult,
  });
}

class OnboardingChatScreen extends StatefulWidget {
  final VoidCallback onCompleted;

  const OnboardingChatScreen({super.key, required this.onCompleted});

  @override
  State<OnboardingChatScreen> createState() => _OnboardingChatScreenState();
}

class _OnboardingChatScreenState extends State<OnboardingChatScreen> {
  final GeminiService _geminiService = GeminiService();
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<ChatMessage> _messages = [];
  final List<Map<String, String>> _dialogueHistory = [];

  int _currentQuestionIndex = 1;
  String _userName = '';
  String _initialPreferenceText = '';
  String _currentEngine = 'flash';
  bool _isAiTyping = false;
  bool _isCompleted = false;

  @override
  void initState() {
    super.initState();
    _startQuestionnaire();
  }

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _startQuestionnaire() {
    const q1 =
        "Welcome to LocalLens! 👋 I'm your neighborhood AI guide. Before we begin, what should I call you?";
    setState(() {
      _currentQuestionIndex = 1;
      _messages.add(
        const ChatMessage(
          isUser: false,
          text: q1,
        ),
      );
      _dialogueHistory.add({'role': 'assistant', 'text': q1});
    });
  }

  Future<void> _handleUserSubmit(String input) async {
    final text = input.trim();
    if (text.isEmpty || _isAiTyping || _isCompleted) return;

    _textController.clear();

    setState(() {
      _messages.add(ChatMessage(isUser: true, text: text));
      _dialogueHistory.add({'role': 'user', 'text': text});
      _isAiTyping = true;
    });
    _scrollToBottom();

    // Question 1 answered: Record Name, ask Question 2
    if (_currentQuestionIndex == 1) {
      _userName = text;
      await Future.delayed(const Duration(milliseconds: 400));
      if (!mounted) return;

      final q2 =
          "Great to meet you, $_userName! To help me tailor authentic hidden gems for you: what kind of traveler are you? For instance, do you love off-the-grid outdoor adventures, indoor games & sports, exploring local restaurants and distinct cuisines, or quiet cultural walks?";
      const suggestionsQ2 = [
        'Offbeat Adventure',
        'Street Food & Cuisine',
        'Heritage & Quiet Walk',
        'Indoor Games & Sports',
      ];

      setState(() {
        _currentQuestionIndex = 2;
        _isAiTyping = false;
        _messages.add(
          ChatMessage(
            isUser: false,
            text: q2,
            suggestions: suggestionsQ2,
          ),
        );
        _dialogueHistory.add({'role': 'assistant', 'text': q2});
      });
      _scrollToBottom();
      return;
    }

    // Question 2 answered: Record Core Preference
    if (_currentQuestionIndex == 2) {
      _initialPreferenceText = text;
    }

    // Questions 3 & 4: Ask Gemini for personalized follow-up
    if (_currentQuestionIndex >= 2 && _currentQuestionIndex < 5) {
      final nextQuestionIndex = _currentQuestionIndex + 1;
      final result = await _geminiService.generateOnboardingNextQuestion(
        userName: _userName,
        history: _dialogueHistory,
        questionNumber: nextQuestionIndex,
      );

      if (!mounted) return;

      setState(() {
        _currentQuestionIndex = nextQuestionIndex;
        _currentEngine = result.engineSource;
        _isAiTyping = false;
        _messages.add(
          ChatMessage(
            isUser: false,
            text: result.question,
            suggestions: result.suggestions,
          ),
        );
        _dialogueHistory.add({'role': 'assistant', 'text': result.question});
      });
      _scrollToBottom();
      return;
    }

    // Question 5 answered: Conclude questionnaire and synthesize profile
    if (_currentQuestionIndex == 5) {
      setState(() {
        _isCompleted = true;
      });

      final synthesis = await _geminiService.synthesizeTravelerProfile(
        userName: _userName,
        history: _dialogueHistory,
      );

      if (!mounted) return;

      setState(() {
        _isAiTyping = false;
        _currentEngine = synthesis.engineSource;
        _messages.add(
          ChatMessage(
            isUser: false,
            text:
                "Thanks, $_userName! I have built your personalized traveler persona:",
            profileResult: synthesis,
          ),
        );
      });
      _scrollToBottom();
    }
  }

  Future<void> _finishOnboarding(TravelerProfileSynthesis synthesis) async {
    final profile = UserProfile(
      name: _userName.isNotEmpty ? _userName : 'Traveler',
      preferences: _initialPreferenceText,
      tags: synthesis.tags,
      summary: synthesis.summary,
      completedAt: DateTime.now(),
    );

    await UserService().saveProfile(profile);
    widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('LocalLens Guide'),
        actions: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _currentEngine == 'nano'
                  ? Colors.amber.shade50
                  : Colors.teal.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _currentEngine == 'nano'
                    ? Colors.amber.shade300
                    : Colors.teal.shade200,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _currentEngine == 'nano' ? Icons.bolt : Icons.auto_awesome,
                  size: 13,
                  color: _currentEngine == 'nano'
                      ? Colors.amber.shade900
                      : Colors.teal.shade800,
                ),
                const SizedBox(width: 4),
                Text(
                  _currentEngine == 'nano' ? 'Gemini Nano' : 'Gemini Flash',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: _currentEngine == 'nano'
                        ? Colors.amber.shade900
                        : Colors.teal.shade900,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Container(
            margin: const EdgeInsets.only(right: 12),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.softContainer(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.badgeBorder(context)),
            ),
            child: Text(
              _isCompleted
                  ? 'Ready'
                  : 'Q$_currentQuestionIndex/5',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: AppTheme.badgeText(context),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Chat Message Stream
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length + (_isAiTyping ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == _messages.length && _isAiTyping) {
                    return _buildTypingIndicator();
                  }

                  final msg = _messages[index];
                  return _buildMessageItem(msg);
                },
              ),
            ),

            // Quick Reply Suggestions (from latest message)
            if (!_isAiTyping &&
                !_isCompleted &&
                _messages.isNotEmpty &&
                _messages.last.suggestions.isNotEmpty)
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _messages.last.suggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final suggestion = _messages.last.suggestions[i];
                    return ActionChip(
                      label: Text(suggestion),
                      backgroundColor: Colors.teal.shade50,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        color: Colors.teal.shade900,
                        fontWeight: FontWeight.w600,
                      ),
                      onPressed: () => _handleUserSubmit(suggestion),
                    );
                  },
                ),
              ),

            // Bottom Input Bar
            if (!_isCompleted)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: _currentQuestionIndex == 1
                              ? 'Enter your name...'
                              : 'Type your answer...',
                          filled: true,
                          fillColor: Colors.grey.shade100,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide.none,
                          ),
                        ),
                        onSubmitted: _handleUserSubmit,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.teal,
                      ),
                      onPressed: () =>
                          _handleUserSubmit(_textController.text),
                      icon: const Icon(Icons.send, color: Colors.white),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageItem(ChatMessage msg) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.teal.shade700,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomLeft: Radius.circular(16),
            ),
          ),
          child: Text(
            msg.text,
            style: const TextStyle(
              fontSize: 14,
              color: Colors.white,
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, right: 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppTheme.badgeBackground(context),
                  child: Icon(
                    Icons.auto_awesome,
                    size: 16,
                    color: AppTheme.badgeText(context),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.softContainer(context),
                      borderRadius: const BorderRadius.only(
                        topRight: Radius.circular(16),
                        bottomLeft: Radius.circular(16),
                        bottomRight: Radius.circular(16),
                      ),
                    ),
                    child: Text(
                      msg.text,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: Theme.of(context).textTheme.bodyMedium?.color,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (msg.profileResult != null) ...[
              const SizedBox(height: 12),
              _buildProfileCard(msg.profileResult!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCard(TravelerProfileSynthesis result) {
    return Container(
      margin: const EdgeInsets.only(left: 40, top: 4, bottom: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.isDark(context)
              ? AppTheme.darkBorder
              : Colors.teal.shade300,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.badge, color: AppTheme.badgeText(context), size: 20),
              const SizedBox(width: 8),
              Text(
                '$_userName\'s Traveler Profile',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            result.summary,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: Theme.of(context).textTheme.bodyMedium?.color,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: result.tags.map((tag) {
              return Chip(
                avatar: const Icon(Icons.tag, size: 14),
                label: Text(tag),
                backgroundColor: AppTheme.badgeBackground(context),
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.badgeText(context),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.teal.shade800,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
            onPressed: () => _finishOnboarding(result),
            icon: const Icon(Icons.explore),
            label: const Text('Start Exploring LocalLens'),
          ),
        ],
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12, left: 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.teal.shade700,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _currentQuestionIndex == 5 && _isCompleted
                  ? 'Gemini is synthesizing your profile...'
                  : 'Gemini is thinking...',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}
