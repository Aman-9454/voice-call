import mongoose from 'mongoose';

const settingsSchema = new mongoose.Schema(
  {
    user: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, unique: true },
    enabled: { type: Boolean, default: true },
    assistantName: { type: String, default: 'Assistant' },
    languages: { type: [String], default: ['hi-IN', 'en-IN'] },
    tone: { type: String, enum: ['friendly', 'formal', 'brief'], default: 'friendly' },
    status: { type: String, default: '' },
    instructions: { type: String, default: '' },
    answerAfterSeconds: { type: Number, default: 25 },
  },
  { timestamps: true },
);

export const AssistantSettings = mongoose.model('AssistantSettings', settingsSchema);
