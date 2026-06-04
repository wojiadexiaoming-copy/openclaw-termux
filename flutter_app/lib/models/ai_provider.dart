import 'package:flutter/material.dart';

/// Metadata for an AI model provider that can be configured
/// to power the OpenClaw gateway.
class AiProvider {
  final String id;
  final String name;
  final String description;
  final IconData icon;
  final Color color;
  final String baseUrl;
  final List<String> defaultModels;
  final String apiKeyHint;

  const AiProvider({
    required this.id,
    required this.name,
    required this.description,
    required this.icon,
    required this.color,
    required this.baseUrl,
    required this.defaultModels,
    required this.apiKeyHint,
  });

  static const anthropic = AiProvider(
    id: 'anthropic',
    name: 'Anthropic',
    description: 'Claude models — advanced reasoning and coding',
    icon: Icons.psychology,
    color: Color(0xFFD97706),
    baseUrl: 'https://api.anthropic.com/v1',
    defaultModels: [
      'claude-sonnet-4-20250514',
      'claude-opus-4-20250514',
      'claude-haiku-4-20250506',
    ],
    apiKeyHint: 'sk-ant-...',
  );

  static const openai = AiProvider(
    id: 'openai',
    name: 'OpenAI',
    description: 'GPT and o-series models',
    icon: Icons.auto_awesome,
    color: Color(0xFF10A37F),
    baseUrl: 'https://api.openai.com/v1',
    defaultModels: [
      'gpt-4o',
      'gpt-4o-mini',
      'o1',
      'o1-mini',
      'gpt-4-turbo',
    ],
    apiKeyHint: 'sk-...',
  );

  static const google = AiProvider(
    id: 'google',
    name: 'Google Gemini',
    description: 'Gemini family of multimodal models',
    icon: Icons.diamond,
    color: Color(0xFF4285F4),
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta',
    defaultModels: [
      'gemini-2.5-pro',
      'gemini-2.5-flash',
      'gemini-2.0-flash',
      'gemini-1.5-pro',
    ],
    apiKeyHint: 'AIza...',
  );

  static const openrouter = AiProvider(
    id: 'openrouter',
    name: 'OpenRouter',
    description: 'Unified API for hundreds of models',
    icon: Icons.route,
    color: Color(0xFF6366F1),
    baseUrl: 'https://openrouter.ai/api/v1',
    defaultModels: [
      'anthropic/claude-sonnet-4',
      'openai/gpt-4o',
      'google/gemini-2.5-pro',
      'meta-llama/llama-3.1-405b-instruct',
    ],
    apiKeyHint: 'sk-or-...',
  );

  static const nvidia = AiProvider(
    id: 'nvidia',
    name: 'NVIDIA NIM',
    description: 'GPU-optimized inference endpoints',
    icon: Icons.memory,
    color: Color(0xFF76B900),
    baseUrl: 'https://integrate.api.nvidia.com/v1',
    defaultModels: [
      'meta/llama-3.1-405b-instruct',
      'meta/llama-3.1-70b-instruct',
      'meta/llama-3.3-70b-instruct',
      'nvidia/nemotron-4-340b-instruct',
      'deepseek-ai/deepseek-r1',
    ],
    apiKeyHint: 'nvapi-...',
  );

  static const deepseek = AiProvider(
    id: 'deepseek',
    name: 'DeepSeek',
    description: 'High-performance open models',
    icon: Icons.explore,
    color: Color(0xFF0EA5E9),
    baseUrl: 'https://api.deepseek.com/v1',
    defaultModels: [
      'deepseek-chat',
      'deepseek-reasoner',
    ],
    apiKeyHint: 'sk-...',
  );

  static const xai = AiProvider(
    id: 'xai',
    name: 'xAI',
    description: 'Grok models from xAI',
    icon: Icons.bolt,
    color: Color(0xFFEF4444),
    baseUrl: 'https://api.x.ai/v1',
    defaultModels: [
      'grok-3',
      'grok-3-mini',
      'grok-2',
    ],
    apiKeyHint: 'xai-...',
  );

  static const siliconflow = AiProvider(
    id: 'siliconflow',
    name: 'SiliconFlow (硅基流动)',
    description: 'High-performance LLM hosting (DeepSeek, Qwen, GLM)',
    icon: Icons.cloud_queue,
    color: Color(0xFF2563EB),
    baseUrl: 'https://api.siliconflow.cn/v1',
    defaultModels: [
      'deepseek-ai/DeepSeek-V3',
      'deepseek-ai/DeepSeek-R1',
      'Qwen/Qwen2.5-Coder-32B-Instruct',
      'Qwen/Qwen2.5-72B-Instruct',
      'THUDM/glm-4-9b-chat',
    ],
    apiKeyHint: 'sk-...',
  );

  static const zhipu = AiProvider(
    id: 'zhipu',
    name: 'Zhipu AI (智谱)',
    description: 'GLM series self-developed models by Zhipu AI',
    icon: Icons.science,
    color: Color(0xFF1E3A8A),
    baseUrl: 'https://open.bigmodel.cn/api/paas/v4',
    defaultModels: [
      'glm-4-plus',
      'glm-4-flash',
      'glm-4v-plus',
    ],
    apiKeyHint: 'your-api-key',
  );

  static const moonshot = AiProvider(
    id: 'moonshot',
    name: 'Moonshot AI (月之暗面)',
    description: 'Kimi chat & Moonshot models with long context',
    icon: Icons.dark_mode,
    color: Color(0xFFEA580C),
    baseUrl: 'https://api.moonshot.cn/v1',
    defaultModels: [
      'moonshot-v1-8k',
      'moonshot-v1-32k',
      'moonshot-v1-128k',
    ],
    apiKeyHint: 'sk-...',
  );

  static const custom = AiProvider(
    id: 'custom',
    name: 'Custom / CLIProxy',
    description: 'Any OpenAI-compatible API (e.g. 9Router on port 20128)',
    icon: Icons.tune,
    color: Color(0xFF8B5CF6),
    baseUrl: 'http://127.0.0.1:20128/v1',
    defaultModels: [
      'claude-sonnet-4-20250514',
      'gemini-2.5-pro',
      'gpt-4o',
    ],
    apiKeyHint: 'your-api-key (or any string if not required)',
  );

  /// All available AI providers.
  static const all = [
    anthropic,
    openai,
    google,
    openrouter,
    nvidia,
    deepseek,
    xai,
    siliconflow,
    zhipu,
    moonshot,
    custom
  ];
}
