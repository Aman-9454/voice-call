import mongoose from 'mongoose';

const callSchema = new mongoose.Schema(
  {
    caller: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    callee: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    roomName: { type: String, required: true, unique: true },
    status: {
      type: String,
      enum: ['ringing', 'answered', 'assistant', 'completed', 'missed'],
      default: 'ringing',
    },
    ringUntil: { type: Date, required: true },
    answeredAt: Date,
    endedAt: Date,
  },
  { timestamps: true },
);

export const Call = mongoose.model('Call', callSchema);
