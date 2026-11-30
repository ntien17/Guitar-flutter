import parser from '@typescript-eslint/parser';

export default [{
  files: ['**/*.{ts,tsx}'],
  languageOptions: {
    parser,
    parserOptions: { ecmaFeatures: { jsx: true }, sourceType: 'module' },
  },
  rules: {
    'no-async-promise-executor': 'error',
    'no-constant-binary-expression': 'error',
    'no-debugger': 'error',
    'no-dupe-else-if': 'error',
    'no-eval': 'error',
    'no-fallthrough': 'error',
    'no-unreachable': 'error',
    'no-unsafe-finally': 'error',
  },
}];
